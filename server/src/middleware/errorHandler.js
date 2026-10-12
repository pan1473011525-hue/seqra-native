function clientError(err) {
  const status = Number.isInteger(err.status) && err.status >= 400 && err.status < 600 ? err.status : 500;
  if (status === 413) return { status, code: "PAYLOAD_TOO_LARGE", message: "数据量超过单次同步上限，请分批同步" };
  if (err.type === "entity.parse.failed") return { status: 400, code: "INVALID_JSON_BODY", message: "请求体必须是有效的 JSON 对象" };
  // Application-defined 4xx errors are actionable. Database and unexpected
  // failures never expose SQL, paths, constraint names or stack traces.
  if (status < 500 && typeof err.code === "string" && !err.code.startsWith("SQLITE")) {
    return { status, code: err.code, message: err.message };
  }
  return { status, code: status < 500 ? "INVALID_REQUEST" : "INTERNAL_ERROR",
    message: status < 500 ? "请求无效，请检查后重试" : "服务暂时无法完成请求，请重试或查看服务器日志" };
}

function errorHandler(err, _req, res, _next) {
  console.error("[error]", err.stack || err.message || err);
  if (res.headersSent) return;
  const { status, code, message } = clientError(err);
  res.status(status).json({ ok: false, error: { code, message } });
}

module.exports = errorHandler;
module.exports.clientError = clientError;
