const request = require("supertest");
const app = require("../src/app");

describe("Application Routes", () => {
  describe("GET /", () => {
    it("should return service info", async () => {
      const res = await request(app).get("/");
      expect(res.statusCode).toBe(200);
      expect(res.body).toHaveProperty("service", "devops-e2e-app");
      expect(res.body).toHaveProperty("status", "running");
      expect(res.body).toHaveProperty("version");
      expect(res.body).toHaveProperty("timestamp");
    });
  });

  describe("GET /healthz", () => {
    it("should return 200 for liveness probe", async () => {
      const res = await request(app).get("/healthz");
      expect(res.statusCode).toBe(200);
      expect(res.body).toEqual({ status: "ok" });
    });
  });

  describe("GET /ready", () => {
    it("should return 200 for readiness probe", async () => {
      const res = await request(app).get("/ready");
      expect(res.statusCode).toBe(200);
      expect(res.body).toEqual({ status: "ready" });
    });
  });

  describe("GET /api/info", () => {
    it("should return application info", async () => {
      const res = await request(app).get("/api/info");
      expect(res.statusCode).toBe(200);
      expect(res.body).toHaveProperty("app", "devops-e2e-app");
      expect(res.body).toHaveProperty("version");
      expect(res.body).toHaveProperty("environment");
      expect(res.body).toHaveProperty("uptime");
      expect(res.body).toHaveProperty("memoryUsage");
    });
  });

  describe("GET /nonexistent", () => {
    it("should return 404 for unknown routes", async () => {
      const res = await request(app).get("/nonexistent");
      expect(res.statusCode).toBe(404);
      expect(res.body).toEqual({ error: "Not found" });
    });
  });
});
