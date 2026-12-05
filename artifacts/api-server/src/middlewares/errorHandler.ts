import type { ErrorRequestHandler } from "express";
import { logger } from "../lib/logger.js";

/**
 * Final error handler: always JSON. Error messages are never sent to the client
 * because they can quote the request body or expose internals.
 */
export const errorHandler: ErrorRequestHandler = (err, _req, res, next) => {
  const raw: unknown = err?.status ?? err?.statusCode;
  const status = typeof raw === "number" && raw >= 400 && raw < 500 ? raw : 500;
  if (status === 500) logger.error({ err }, "Unhandled request error");
  // A partly sent response can only be torn down, which Express does for us.
  if (res.headersSent) return next(err);
  let message = status === 500 ? "Internal server error." : "Invalid request.";
  if (err?.type === "entity.parse.failed") message = "Invalid JSON body.";
  if (status === 413) message = "Request body too large.";
  res.status(status).json({ error: message });
};
