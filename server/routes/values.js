const express = require('express');
const { getAll, getCurrent, create } = require('../handlers/values');

const router = express.Router();

router.get('/all', getAll);
router.get('/current', getCurrent);
router.post('/', create);

module.exports = router;
