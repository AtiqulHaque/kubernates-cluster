function formatError(err) {
  return String(err && err.message ? err.message : err);
}

function log(level, msg, fields) {
  const entry = Object.assign(
    {
      level: level,
      msg: msg,
      ts: new Date().toISOString(),
    },
    fields || {}
  );

  const line = JSON.stringify(entry);
  if (level === 'error') {
    console.error(line);
  } else {
    console.log(line);
  }
}

function logInfo(msg, fields) {
  log('info', msg, fields);
}

function logError(msg, fields) {
  log('error', msg, fields);
}

module.exports = {
  logInfo: logInfo,
  logError: logError,
  formatError: formatError,
};
