const { Pool } = require('pg');
const keys = require('../keys');
const { logError, formatError } = require('../logger');

const pgClient = new Pool({
  user: keys.pgUser,
  host: keys.pgHost,
  database: keys.pgDatabase,
  password: keys.pgPassword,
  port: keys.pgPort,
});

function init() {
  return pgClient
    .query('CREATE TABLE IF NOT EXISTS values (number INT)')
    .catch((err) => {
      logError('postgres init failed', { error: formatError(err) });
    });
}

function getAllValues() {
  return pgClient.query('SELECT * from values').then((result) => result.rows);
}

function insertValue(index) {
  return pgClient.query('INSERT INTO values(number) VALUES($1)', [index]);
}

module.exports = {
  pgClient: pgClient,
  init: init,
  getAllValues: getAllValues,
  insertValue: insertValue,
};
