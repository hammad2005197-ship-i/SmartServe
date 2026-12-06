'use strict';
const multer = require('multer');

/** In-memory upload (max 5 MB per image, max 6 files). Files go to private storage afterwards. */
const upload = multer({
  storage: multer.memoryStorage(),
  limits: { fileSize: 5 * 1024 * 1024, files: 6 },
});

module.exports = upload;
