const mongoose = require("mongoose");

module.exports = async () => {
    if (!process.env.MONGO_CONN_STR) {
        throw new Error("MONGO_CONN_STR is required");
    }
    const connectionParams = {
        useNewUrlParser: true,
        useUnifiedTopology: true,
        useFindAndModify: false,
        serverSelectionTimeoutMS: 5000,
    };
    if (/^(true|1)$/i.test(process.env.USE_DB_AUTH || "")) {
        connectionParams.user = process.env.MONGO_USERNAME;
        connectionParams.pass = process.env.MONGO_PASSWORD;
    }

    // Initial DNS/database availability must not require a pod restart.
    // After connection, the MongoDB driver handles reconnection automatically.
    for (;;) {
        try {
            await mongoose.connect(process.env.MONGO_CONN_STR, connectionParams);
            console.log("Connected to database.");
            return;
        } catch (error) {
            console.error(`Database unavailable (${error.name}); retrying in 5 seconds.`);
            await new Promise(resolve => setTimeout(resolve, 5000));
        }
    }
};
