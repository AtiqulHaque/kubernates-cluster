const keys = require('./keys');
const { logInfo, logError, formatError } = require('./logger');
const redis = require('./redis');
const kafka = require('./kafka');

logInfo('worker starting', {
  redisHost: keys.redisHost,
  redisPort: keys.redisPort,
  kafkaBrokers: keys.kafkaBrokers,
  kafkaTopic: keys.kafkaTopic,
  kafkaGroupId: keys.kafkaGroupId,
});

function fib(index) {
  if (index < 2) return 1;
  return fib(index - 1) + fib(index - 2);
}

kafka
  .start(async ({ topic, partition, offset, payload }) => {
    const started = Date.now();
    const indexStr = String(payload.index);
    const index = parseInt(indexStr, 10);

    logInfo('received fibonacci job', {
      topic: topic,
      partition: partition,
      offset: offset,
      index: indexStr,
    });

    if (Number.isNaN(index)) {
      logError('invalid fibonacci index', { index: indexStr });
      return;
    }

    try {
      const result = fib(index);
      redis.setResult(indexStr, result);

      logInfo('fibonacci calculated', {
        index: index,
        result: result,
        durationMs: Date.now() - started,
        topic: topic,
        partition: partition,
        offset: offset,
      });
    } catch (err) {
      logError('fibonacci calculation failed', {
        index: index,
        error: formatError(err),
      });
      throw err;
    }
  })
  .catch((err) => {
    logError('kafka consumer failed to start', { error: formatError(err) });
    process.exit(1);
  });
