'use strict';
const express = require('express');
const db = require('../db');
const storage = require('../services/storage');
const settings = require('../services/settings');
const upload = require('../middleware/upload');
const { requireUser, loadProvider } = require('../middleware/auth');
const { ah, bad, ApiError, str, num } = require('../utils');

const router = express.Router();
router.use(requireUser, loadProvider);

router.get('/', ah(async (req, res) => {
  const pid = req.provider.Id;
  const s = await settings.getAll();
  const w = await db.one('SELECT Balance, TotalEarnings, TotalCommission, UpdatedAt FROM Wallets WHERE ProviderId=@pid', { pid });
  const tx = await db.query('SELECT TOP 100 * FROM WalletTransactions WHERE ProviderId=@pid ORDER BY Id DESC', { pid });
  const topups = await db.query('SELECT TOP 50 Id, Method, Amount, TransactionId, Status, RejectReason, CreatedAt, ReviewedAt FROM TopUpRequests WHERE ProviderId=@pid ORDER BY Id DESC', { pid });
  const payments = await db.query('SELECT TOP 50 * FROM Payments WHERE ProviderId=@pid ORDER BY Id DESC', { pid });
  const balance = Number(w.Balance);
  res.json({
    wallet: {
      balance, totalEarnings: Number(w.TotalEarnings), totalCommission: Number(w.TotalCommission),
      commissionDue: balance < 0 ? -balance : 0, commissionPercent: s.freeModeActive ? 0 : s.CommissionPercent,
      freeMode: s.freeModeActive,
    },
    transactions: tx, topups, payments,
  });
}));

/** Active receiving accounts — always loaded live from the database (never hard-coded in the app). */
router.get('/payment-accounts', ah(async (_req, res) => {
  const rows = await db.query(
    `SELECT Id, Method, AccountHolderName, AccountNumber, MobileNumber, BankName, IBAN, BranchInfo, QrCodePath, Instructions, IsDefault
     FROM PaymentAccounts WHERE IsActive=1 AND IsDeleted=0 ORDER BY IsDefault DESC, Method, Id`);
  res.json({ accounts: rows });
}));

router.post('/topups', upload.single('receipt'), ah(async (req, res) => {
  if (['PermanentlyBlocked', 'Rejected'].includes(req.provider.Status)) throw new ApiError(403, 'Your account cannot top up');
  const accountId = num(req.body.accountId, { name: 'Payment account', min: 1 });
  const amount = num(req.body.amount, { name: 'Amount', min: 100, max: 500000 });
  const transactionId = str(req.body.transactionId, { name: 'Transaction ID', min: 4, max: 60 }).toUpperCase().replace(/\s+/g, '');
  if (!req.file) throw bad('Please upload the payment receipt');
  const acc = await db.one('SELECT Id, Method FROM PaymentAccounts WHERE Id=@id AND IsActive=1 AND IsDeleted=0', { id: accountId });
  if (!acc) throw bad('This payment account is no longer active. Please refresh and choose another.');
  if (await db.one('SELECT Id FROM TopUpRequests WHERE Method=@m AND TransactionId=@t', { m: acc.Method, t: transactionId })) {
    throw new ApiError(409, 'This transaction ID has already been submitted', 'DUPLICATE_TXN');
  }
  const pending = await db.one(`SELECT COUNT(*) AS N FROM TopUpRequests WHERE ProviderId=@pid AND Status='Pending'`, { pid: req.provider.Id });
  if (pending.N >= 3) throw bad('You already have 3 pending top-up requests. Please wait for admin verification.');
  const receipt = await storage.save(req.file, 'receipts');
  try {
    const row = await db.one(
      `INSERT INTO TopUpRequests (ProviderId, AccountId, Method, Amount, TransactionId, ReceiptPath)
       OUTPUT INSERTED.* VALUES (@pid, @acc, @m, @amt, @t, @r)`,
      { pid: req.provider.Id, acc: acc.Id, m: acc.Method, amt: amount, t: transactionId, r: receipt });
    res.status(201).json({ topup: row, message: 'Top-up request submitted. Your wallet will be credited after admin verification.' });
  } catch (e) {
    await storage.remove(receipt);
    if (/UNIQUE|duplicate/i.test(e.message)) throw new ApiError(409, 'This transaction ID has already been submitted', 'DUPLICATE_TXN');
    throw e;
  }
}));

module.exports = router;
