import express, { type Express } from "express";
import cors from "cors";
import pinoHttp from "pino-http";
import router from "./routes/index.js";
import { logger } from "./lib/logger.js";
import { errorHandler } from "./middlewares/errorHandler.js";

const app: Express = express();

// Both hosts terminate TLS at a trusted proxy. Read the client's address from
// X-Forwarded-For there, so per-client limits do not collapse into one bucket.
// Fly Proxy appends the client's address and then this app's own public address,
// so the client is second from the end. Vercel ends with the client's address.
app.set(
  "trust proxy",
  process.env["FLY_APP_NAME"] ? 2 : process.env["VERCEL"] ? 1 : false,
);

const defaultCorsOrigins = [
  "https://beckify.com",
  "https://www.beckify.com",
  "http://localhost:3000",
  "http://127.0.0.1:3000",
];
const corsOrigins = new Set(
  (process.env["CORS_ORIGINS"] ?? defaultCorsOrigins.join(","))
    .split(",")
    .map((origin) => origin.trim())
    .filter(Boolean),
);

app.disable("x-powered-by");
app.use((_req, res, next) => {
  res.setHeader("X-Content-Type-Options", "nosniff");
  res.setHeader("Referrer-Policy", "no-referrer");
  next();
});

app.use(
  pinoHttp({
    logger,
    serializers: {
      req(req) {
        return {
          id: req.id,
          method: req.method,
          url: req.url?.split("?")[0],
        };
      },
      res(res) {
        return {
          statusCode: res.statusCode,
        };
      },
    },
  }),
);
app.use(cors({
  // iOS URLSession sends no Origin — allow those requests.
  // Safari on beckify.com sends Origin: https://beckify.com (allow-listed).
  origin(origin, callback) {
    callback(null, !origin || corsOrigins.has(origin));
  },
  methods: ["GET", "POST"],
  allowedHeaders: ["Content-Type", "Authorization"],
  maxAge: 86400,
}));
// Keep the large parser scoped to the image endpoint. Other routes do not need
// multi-megabyte request bodies and should reject oversized JSON early.
app.use("/api/analyze-tdr", express.json({ limit: "12mb" }));
app.use("/api/analyze-nameplate", express.json({ limit: "12mb" }));
app.use("/api/analyze-panel", express.json({ limit: "12mb" }));
// Auto-detect voice clips arrive as short base64 audio (4 MB decoded max).
app.use("/api/translate/transcribe", express.json({ limit: "6mb" }));
app.use(express.json({ limit: "64kb" }));
app.use(express.urlencoded({ extended: true, limit: "64kb" }));

app.use("/api", router);

// Must stay last so it also catches body-parser errors.
app.use(errorHandler);

export default app;
