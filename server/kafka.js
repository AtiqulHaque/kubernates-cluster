const { Kafka } = require('kafkajs');
const keys = require('./keys');
const { logInfo, logError, formatError } = require('./logger');

const kafka = new Kafka({
  clientId: 'fibonacci-server',
  brokers: keys.kafkaBrokers,
  retry: {
    initialRetryTime: 300,
    retries: 10,
  },
});

const producer = kafka.producer();
let producerReady = false;

async function start() {
  try {
    await producer.connect();
    producerReady = true;
    logInfo('kafka producer connected', {
      brokers: keys.kafkaBrokers,
      topic: keys.kafkaTopic,
    });
  } catch (err) {
    logError('kafka producer connect failed', { error: formatError(err) });
    setTimeout(start, 3000);
  }
}

function isReady() {
  return producerReady;
}

async function sendJob(index) {
  await producer.send({
    topic: keys.kafkaTopic,
    messages: [
      {
        key: String(index),
        value: JSON.stringify({
          index: String(index),
          requestedAt: new Date().toISOString(),
        }),
      },
    ],
  });

  logInfo('kafka job produced', {
    topic: keys.kafkaTopic,
    index: index,
  });
}

module.exports = {
  start: start,
  isReady: isReady,
  sendJob: sendJob,
};
