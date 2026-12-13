const redis = require('redis');
const keys = require('./keys');
const { logError, formatError } = require('./logger');

const redisClient = redis.createClient({
  host: keys.redisHost,
  port: keys.redisPort,
  retry_strategy: () => 1000,
});

function getCurrentValues() {
  return new Promise((resolve, reject) => {
    redisClient.hgetall('values', (err, values) => {
      if (err) {
        logError('failed to fetch current values from redis', {
          error: formatError(err),
        });
        return reject(err);
      }
      resolve(values);
    });
  });
}

function setPlaceholder(index) {
  redisClient.hset('values', index, 'Nothing yet!');
}

module.exports = {
  redisClient: redisClient,
  getCurrentValues: getCurrentValues,
  setPlaceholder: setPlaceholder,
};
