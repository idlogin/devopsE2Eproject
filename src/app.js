const express = require("express");

const app = express();

app.use(express.json());

// Request logging middleware
app.use((req, res, next) => {
  const start = Date.now();
  res.on("finish", () => {
    const duration = Date.now() - start;
    console.log(`${req.method} ${req.path} ${res.statusCode} ${duration}ms`);
  });
  next();
});

// ── Routes ───────────────────────────────────────────────────────────

app.get("/", (req, res) => {
  res.json({
    service: "devops-e2e-app",
    version: process.env.APP_VERSION || "local",
    status: "running",
    timestamp: new Date().toISOString(),
  });
});

// Kubernetes liveness probe
app.get("/healthz", (req, res) => {
  res.status(200).json({ status: "ok" });
});

// Kubernetes readiness probe
app.get("/ready", (req, res) => {
  res.status(200).json({ status: "ready" });
});

// Simple API endpoint
app.get("/api/info", (req, res) => {
  res.json({
    app: "devops-e2e-app",
    version: process.env.APP_VERSION || "local",
    environment: process.env.NODE_ENV || "development",
    uptime: process.uptime(),
    memoryUsage: process.memoryUsage().rss,
  });
});

// 404 handler
app.use((req, res) => {
  res.status(404).json({ error: "Not found" });
});

// Error handler
app.use((err, req, res, _next) => {
  console.error("Unhandled error:", err.message);
  res.status(500).json({ error: "Internal server error" });
});

module.exports = app;
