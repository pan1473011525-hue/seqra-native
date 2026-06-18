const path = require("node:path");

const PORT = parseInt(process.env.PORT || "3100", 10);
const HOST = "0.0.0.0";

const DATA_DIR = path.resolve(__dirname, "..", "data");
const DB_PATH = path.join(DATA_DIR, "xiaoma-planner-server.sqlite");

const SERVICE_NAME = "xiaoma-planner-lan-server";
const VERSION = "0.1.0";
const API_VERSION = "v1";

module.exports = { PORT, HOST, DATA_DIR, DB_PATH, SERVICE_NAME, VERSION, API_VERSION };
