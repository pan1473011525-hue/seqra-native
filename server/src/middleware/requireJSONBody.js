// DELETE deliberately permits no body: the iOS placement API signs an empty
// payload. Mutating endpoints that read fields require a JSON object first.
function requireJSONBody(req, _res, next) {
  // body-parser may represent an empty JSON payload as {}, so also inspect
  // the parsed bytes / declared zero length rather than accepting that sentinel.
  const empty = req.rawBody?.length === 0 || (typeof req.get === "function" && req.get("content-length") === "0");
  if (["POST", "PUT", "PATCH"].includes(req.method)
      && (empty || !req.body || typeof req.body !== "object" || Array.isArray(req.body))) {
    const error = new Error("请求体必须是 JSON 对象");
    error.status = 400;
    error.code = "INVALID_JSON_BODY";
    return next(error);
  }
  next();
}

module.exports = requireJSONBody;
