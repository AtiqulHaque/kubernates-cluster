const redis = require('redis');
const keys = require('./keys');
const { logInfo, logError, formatError } = require('./logger');

const redisClient = redis.createClient({
  host: keys.redisHost,
  port: keys.redisPort,
  retry_strategy: () => 1000,
});

redisClient.on('connect', () => {
  logInfo('redis client connected');
});

redisClient.on('error', (err) => {
  logError('redis client error', { error: formatError(err) });
});

function setResult(index, result) {
  redisClient.hset('values', String(index), result);
}

module.exports = {
  redisClient: redisClient,
  setResult: setResult,
};
