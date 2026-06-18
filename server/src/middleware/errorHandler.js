function errorHandler(err, _req, res, _next) {
  console.error("[error]", err.stack || err.message || err);

  if (res.headersSent) {
    return;
  }

  res.status(err.status || 500).json({
    ok: false,
    error: {
      code: err.code || "INTERNAL_ERROR",
      message: err.message || "Internal server error",
    },
  });
}

module.exports = errorHandler;
