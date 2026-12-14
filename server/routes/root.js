const express = require('express');
const { getRoot } = require('../handlers/root');

const router = express.Router();

router.get('/', getRoot);

module.exports = router;
