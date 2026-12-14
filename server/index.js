const express = require('express');
const bodyParser = require('body-parser');
const cors = require('cors');
const { logInfo } = require('./logger');
const postgres = require('./db/postgres');
const kafka = require('./kafka');
const { registerRoutes } = require('./routes');

const app = express();
app.use(cors());
app.use(bodyParser.json());

postgres.init();
kafka.start();
registerRoutes(app);

app.listen(5000, () => {
  logInfo('server listening', { port: 5000 });
});
