const rootRouter = require('./root');
const valuesRouter = require('./values');

function registerRoutes(app) {
  app.use('/', rootRouter);
  app.use('/values', valuesRouter);
}

module.exports = {
  registerRoutes: registerRoutes,
};
