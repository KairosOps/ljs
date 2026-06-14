-- Factory epilogue: return the freshly-populated env table so the loaded
-- preamble chunk yields it as its return value (used by M.load_runtime).
return _ljs_populate_dynamic_env()
