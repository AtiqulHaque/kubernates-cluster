const { Kafka } = require('kafkajs');
const keys = require('./keys');
const { logInfo } = require('./logger');

const kafka = new Kafka({
  clientId: 'fibonacci-worker',
  brokers: keys.kafkaBrokers,
  retry: {
    initialRetryTime: 300,
    retries: 10,
  },
});

const consumer = kafka.consumer({ groupId: keys.kafkaGroupId });

async function start(onMessage) {
  await consumer.connect();
  await consumer.subscribe({ topic: keys.kafkaTopic, fromBeginning: false });

  logInfo('kafka consumer ready', {
    topic: keys.kafkaTopic,
    groupId: keys.kafkaGroupId,
  });

  await consumer.run({
    eachMessage: async ({ topic, partition, message }) => {
      const raw = message.value ? message.value.toString() : '';
      let payload;

      try {
        payload = JSON.parse(raw);
      } catch (err) {
        // Back-compat: plain index string
        payload = { index: raw };
      }

      await onMessage({
        topic: topic,
        partition: partition,
        offset: message.offset,
        payload: payload,
      });
    },
  });
}

module.exports = {
  start: start,
};
