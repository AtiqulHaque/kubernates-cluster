module.exports = {
  redisHost: process.env.REDIS_HOST,
  redisPort: process.env.REDIS_PORT,
  pgUser: process.env.PGUSER,
  pgHost: process.env.PGHOST,
  pgDatabase: process.env.PGDATABASE,
  pgPassword: process.env.PGPASSWORD,
  pgPort: process.env.PGPORT,
  kafkaBrokers: (process.env.KAFKA_BROKERS || 'kafka-cluster-ip-service:9092').split(','),
  kafkaTopic: process.env.KAFKA_TOPIC || 'fibonacci-jobs',
};
