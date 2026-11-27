const tasks = require("./routes/tasks");
const connection = require("./db");
const mongoose = require("mongoose");
const cors = require("cors");
const express = require("express");
const app = express();

connection().catch(error => {
    console.error(error.message);
    process.exit(1);
});

app.use(express.json());
app.use(cors());
app.get("/ok", (req, res) => res.status(200).send("ok"));
app.get("/readyz", (req, res) => {
    const ready = mongoose.connection.readyState === 1;
    res.status(ready ? 200 : 503).json({ status: ready ? "ready" : "not-ready" });
});
app.use("/api/tasks", tasks);

const port = process.env.PORT || 8080;
const server = app.listen(port, () => console.log(`Listening on port ${port}...`));
const shutdown = () => {
    server.close(() => mongoose.disconnect().finally(() => process.exit(0)));
    setTimeout(() => process.exit(1), 10000).unref();
};
process.once("SIGTERM", shutdown);
process.once("SIGINT", shutdown);
