const { logError, formatError } = require('../logger');
const postgres = require('../db/postgres');
const redis = require('../redis');
const kafka = require('../kafka');

async function getAll(req, res) {
  try {
    const values = await postgres.getAllValues();
    res.send(values);
  } catch (err) {
    logError('failed to fetch values', { error: formatError(err) });
    res.status(500).send({ error: 'Database error' });
  }
}

async function getCurrent(req, res) {
  try {
    const values = await redis.getCurrentValues();
    res.send(values);
  } catch (err) {
    res.status(500).send({ error: 'Redis error' });
  }
}

async function create(req, res) {
  const index = req.body.index;

  if (parseInt(index) > 40) {
    return res.status(422).send('Index too high');
  }

  redis.setPlaceholder(index);
  postgres.insertValue(index);

  if (!kafka.isReady()) {
    logError('kafka producer not ready', { index: index });
    return res.status(503).send({ error: 'Kafka producer not ready' });
  }

  try {
    await kafka.sendJob(index);
    res.send({ working: true });
  } catch (err) {
    logError('kafka produce failed', {
      index: index,
      error: formatError(err),
    });
    res.status(500).send({ error: 'Failed to queue job' });
  }
}

module.exports = {
  getAll: getAll,
  getCurrent: getCurrent,
  create: create,
};
