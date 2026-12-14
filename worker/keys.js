module.exports = {
  redisHost: process.env.REDIS_HOST,
  redisPort: process.env.REDIS_PORT,
  kafkaBrokers: (process.env.KAFKA_BROKERS || 'kafka-cluster-ip-service:9092').split(','),
  kafkaTopic: process.env.KAFKA_TOPIC || 'fibonacci-jobs',
  kafkaGroupId: process.env.KAFKA_GROUP_ID || 'fibonacci-workers',
};
