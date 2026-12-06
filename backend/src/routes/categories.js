'use strict';
const express = require('express');
const db = require('../db');
const settings = require('../services/settings');
const { ah } = require('../utils');

const router = express.Router();

/** Public list of active services/categories (with provider top-up price + free-mode flag). */
router.get('/', ah(async (_req, res) => {
  const rows = await db.query(
    `SELECT c.Id, c.Name, c.Description, c.IconName, c.ProviderTopUpPrice, c.SortOrder,
       (SELECT COUNT(*) FROM Providers p WHERE p.CategoryId=c.Id AND p.Status='Approved') AS ProviderCount
     FROM Categories c WHERE c.IsActive=1 ORDER BY c.SortOrder, c.Name`,
  );
  const s = await settings.getAll();
  res.json({ categories: rows, freeMode: s.freeModeActive, freeModeUntil: s.FreeModeUntil || null });
}));

module.exports = router;
