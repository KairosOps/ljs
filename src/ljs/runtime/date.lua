local Date
do
  local _ljs_date_prototype = {}

  local function _ljs_this_date_value(_ljs_this)
    if type(_ljs_this) == "table" then
      local val = rawget(_ljs_this, "_ljs_date_data")
      if val ~= nil then
        return val
      end
    end
    _ljs_type_error("this is not a Date")
  end

  local _ljs_day_names = { "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat" }
  local _ljs_month_names = {
    "Jan",
    "Feb",
    "Mar",
    "Apr",
    "May",
    "Jun",
    "Jul",
    "Aug",
    "Sep",
    "Oct",
    "Nov",
    "Dec",
  }

  local function _ljs_pad2(n)
    return string.format("%02d", n)
  end

  local function _ljs_pad4(n)
    if n < 0 then
      return "-" .. string.format("%04d", -n)
    end
    return string.format("%04d", n)
  end

  local function _ljs_days_since_epoch(y, m, d)
    local t = os.time({ year = y, month = m + 1, day = d, hour = 0, min = 0, sec = 0 })
    local t0 = os.time({ year = 1970, month = 1, day = 1, hour = 0, min = 0, sec = 0 })
    return math.floor((t - t0) / 86400)
  end

  local function _ljs_local_offset_sec(utc_sec)
    local utc_d = os.date("!*t", utc_sec)
    local local_d = os.date("*t", utc_sec)
    local utc_s = utc_d.hour * 3600 + utc_d.min * 60 + utc_d.sec
    local local_s = local_d.hour * 3600 + local_d.min * 60 + local_d.sec
    local offset = local_s - utc_s
    if local_d.day ~= utc_d.day then
      if local_d.day > utc_d.day or (local_d.day == 1 and utc_d.day > 1) then
        offset = offset + 86400
      else
        offset = offset - 86400
      end
    end
    return offset
  end

  local function _ljs_time_clip(t)
    if t ~= t then
      return 0 / 0
    end
    if math.abs(t) > 8.64e15 then
      return 0 / 0
    end
    return t
  end

  local function _ljs_make_full_year(y)
    if y ~= y or y == math.huge or y == -math.huge then
      return 0 / 0
    end
    if y >= 0 and y <= 99 then
      return 1900 + y
    end
    return y
  end

  local function _ljs_is_finite(x)
    return x == x and x ~= math.huge and x ~= -math.huge
  end

  local function _ljs_date_to_string(tv)
    if tv ~= tv then
      return "Invalid Date"
    end
    local utc_sec = math.floor(tv / 1000)
    local local_d = os.date("*t", utc_sec)
    local offset_ms = _ljs_local_offset_sec(utc_sec) * 1000
    local offset_sign = "+"
    local abs_offset = offset_ms
    if offset_ms < 0 then
      offset_sign = "-"
      abs_offset = -offset_ms
    end
    local offset_h = math.floor(abs_offset / 3600000)
    local offset_min = math.floor((abs_offset % 3600000) / 60000)
    return string.format(
      "%s %s %s %s %s:%s:%s GMT%s%s%s",
      _ljs_day_names[local_d.wday],
      _ljs_month_names[local_d.month],
      _ljs_pad2(local_d.day),
      _ljs_pad4(local_d.year),
      _ljs_pad2(local_d.hour),
      _ljs_pad2(local_d.min),
      _ljs_pad2(local_d.sec),
      offset_sign,
      _ljs_pad2(offset_h),
      _ljs_pad2(offset_min)
    )
  end

  local function _ljs_parse_iso_date(s)
    local y, m, d = s:match("^(%-?%d+)%-(%d%d)%-(%d%d)$")
    if not y then
      return nil
    end
    return tonumber(y), tonumber(m) - 1, tonumber(d)
  end

  local function _ljs_parse_iso_time(s)
    local h, min, sec, frac = s:match("^(%d%d):(%d%d):(%d%d)%.?(%d*)$")
    if not h then
      h, min = s:match("^(%d%d):(%d%d)$")
      if not h then
        return nil
      end
      return tonumber(h), tonumber(min), 0, 0
    end
    local ms = 0
    if frac and #frac > 0 then
      if #frac > 3 then
        frac = frac:sub(1, 3)
      end
      ms = tonumber(frac) * math.pow(10, 3 - #frac)
    end
    return tonumber(h), tonumber(min), tonumber(sec), ms
  end

  local function _ljs_parse_iso_string(s)
    s = s:match("^%s*(.-)%s*$")
    local date_part, time_part
    local tz_specified = false
    local tz_offset = 0
    if s:find("T") then
      date_part, time_part = s:match("^(.-)T(.*)$")
    else
      date_part = s
      time_part = nil
    end
    local y, mo, d = _ljs_parse_iso_date(date_part)
    if not y then
      return nil
    end
    local h, min, sec, ms = 0, 0, 0, 0
    if time_part then
      local tz_sign
      local tz_part
      if time_part:match("[Zz]$") then
        time_part = time_part:sub(1, -2)
        tz_specified = true
      elseif time_part:match("%+%d%d:?%d%d$") then
        time_part, tz_part = time_part:match("^(.-)%+(%d%d:?%d%d)$")
        tz_sign = -1
        tz_specified = true
      elseif time_part:match("%-%d%d:?%d%d$") then
        time_part, tz_part = time_part:match("^(.-)%-(%d%d:?%d%d)$")
        tz_sign = 1
        tz_specified = true
      end
      h, min, sec, ms = _ljs_parse_iso_time(time_part)
      if not h then
        return nil
      end
      if tz_part then
        local th, tm = tz_part:match("^(%d%d):?(%d%d)$")
        tz_offset = tz_sign * (tonumber(th) * 3600 + tonumber(tm) * 60) * 1000
      end
    end
    if tz_specified then
      local days = _ljs_days_since_epoch(y, mo, d)
      local ms_epoch = days * 86400000 + h * 3600000 + min * 60000 + sec * 1000 + ms
      return ms_epoch + tz_offset
    else
      local t = os.time({ year = y, month = mo + 1, day = d, hour = h, min = min, sec = sec })
      return t * 1000 + ms
    end
  end

  local function _ljs_get_now_ms()
    local t = os.time()
    return t * 1000
  end

  _ljs_date_prototype.getTime = _ljs_fn(function(_ljs_this)
    return _ljs_this_date_value(_ljs_this)
  end)

  _ljs_date_prototype.valueOf = _ljs_fn(function(_ljs_this)
    return _ljs_this_date_value(_ljs_this)
  end)

  _ljs_date_prototype.toString = _ljs_fn(function(_ljs_this)
    local tv = _ljs_this_date_value(_ljs_this)
    return _ljs_date_to_string(tv)
  end)

  _ljs_date_prototype.toISOString = _ljs_fn(function(_ljs_this)
    local tv = _ljs_this_date_value(_ljs_this)
    if tv ~= tv then
      _ljs_range_error("Invalid time value")
    end
    local utc_sec = math.floor(tv / 1000)
    local utc_frac = tv - utc_sec * 1000
    if utc_frac < 0 then
      utc_frac = utc_frac + 1000
    end
    local d = os.date("!*t", utc_sec)
    return string.format(
      "%s-%s-%sT%s:%s:%s.%sZ",
      _ljs_pad4(d.year),
      _ljs_pad2(d.month),
      _ljs_pad2(d.day),
      _ljs_pad2(d.hour),
      _ljs_pad2(d.min),
      _ljs_pad2(d.sec),
      string.format("%03d", utc_frac)
    )
  end)

  _ljs_date_prototype.getYear = _ljs_fn(function(_ljs_this)
    local tv = _ljs_this_date_value(_ljs_this)
    if tv ~= tv then
      return 0 / 0
    end
    local utc_sec = math.floor(tv / 1000)
    local local_d = os.date("*t", utc_sec)
    return local_d.year - 1900
  end)

  _ljs_date_prototype.setYear = _ljs_fn(function(_ljs_this, year)
    local time = _ljs_this_date_value(_ljs_this)
    local y = _ljs_to_number(year)
    local local_sec
    local ms_frac
    if time ~= time then
      local_sec = 0
      ms_frac = 0
    else
      local utc_sec = math.floor(time / 1000)
      local offset = _ljs_local_offset_sec(utc_sec)
      local_sec = utc_sec + offset
      ms_frac = time - utc_sec * 1000
    end
    local local_d = os.date("*t", local_sec)
    local full_year = _ljs_make_full_year(y)
    if full_year ~= full_year then
      _ljs_this._ljs_date_data = 0 / 0
      return 0 / 0
    end
    local rebuilt = os.time({
      year = full_year,
      month = local_d.month,
      day = local_d.day,
      hour = local_d.hour,
      min = local_d.min,
      sec = local_d.sec,
    })
    local utc_ms = rebuilt * 1000 + ms_frac - _ljs_local_offset_sec(rebuilt) * 1000
    local result = _ljs_time_clip(utc_ms)
    _ljs_this._ljs_date_data = result
    return result
  end)

  setmetatable(_ljs_date_prototype, { __index = _ljs_object_prototype })

  Date = _ljs_fn(function(_ljs_this, ...)
    local nargs = select("#", ...)
    if _ljs_this == nil then
      local now = _ljs_get_now_ms()
      return _ljs_date_to_string(now)
    end
    local dv
    if nargs == 0 then
      dv = _ljs_get_now_ms()
    elseif nargs == 1 then
      local value = ...
      if type(value) == "table" and rawget(value, "_ljs_date_data") ~= nil then
        dv = rawget(value, "_ljs_date_data")
      elseif type(value) == "string" then
        dv = _ljs_parse_iso_string(value)
        if dv == nil then
          dv = 0 / 0
        end
      else
        dv = _ljs_to_number(value)
      end
      dv = _ljs_time_clip(dv)
    else
      local y = _ljs_to_number(select(1, ...))
      local mo = _ljs_to_number(select(2, ...))
      local dt = nargs > 2 and _ljs_to_number(select(3, ...)) or 1
      local h = nargs > 3 and _ljs_to_number(select(4, ...)) or 0
      local min = nargs > 4 and _ljs_to_number(select(5, ...)) or 0
      local s = nargs > 5 and _ljs_to_number(select(6, ...)) or 0
      local milli = nargs > 6 and _ljs_to_number(select(7, ...)) or 0
      y = _ljs_make_full_year(y)
      -- ECMA-262 §21.4.1.28 MakeDay step 1 (year/month/date) and
      -- §21.4.1.27 MakeTime step 1 (hour/min/sec/ms): any non-finite
      -- component short-circuits to a NaN time value (MakeDate → TimeClip).
      -- _ljs_make_full_year already returns NaN for non-finite year, so
      -- _ljs_is_finite(y) subsumes the old year-only guard.
      if _ljs_is_finite(y) and _ljs_is_finite(mo) and _ljs_is_finite(dt)
        and _ljs_is_finite(h) and _ljs_is_finite(min) and _ljs_is_finite(s)
        and _ljs_is_finite(milli)
      then
        local t = os.time({ year = y, month = mo + 1, day = dt, hour = h, min = min, sec = s })
        dv = _ljs_time_clip(t * 1000 + milli)
      else
        dv = 0 / 0
      end
    end
    _ljs_this._ljs_date_data = dv
    return _ljs_this
  end)
  Date.prototype = _ljs_date_prototype
  _ljs_date_prototype.constructor = Date

  Date.now = _ljs_fn(function()
    return _ljs_get_now_ms()
  end)

  Date.parse = _ljs_fn(function(_ljs_this, s)
    local result = _ljs_parse_iso_string(s)
    if result == nil then
      return 0 / 0
    end
    return result
  end)
end
