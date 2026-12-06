'use strict';
const express = require('express');
const db = require('../db');
const storage = require('../services/storage');
const settings = require('../services/settings');
const upload = require('../middleware/upload');
const { ELIGIBLE_SQL } = require('../services/eligibility');
const { requireUser, loadProvider, requireApprovedProvider } = require('../middleware/auth');
const { ah, bad, ApiError, str, num, oneOf, CNIC_RE, notFound } = require('../utils');
const { profile, currentTermsVersion } = require('./auth');

const router = express.Router();
router.use(requireUser);

const EXPERIENCE = ['Less than 1 year', '1-3 years', '3-5 years', '5-10 years', 'More than 10 years'];

/* ======================= Provider registration ======================= */
router.post('/register',
  upload.fields([{ name: 'cnicFront', maxCount: 1 }, { name: 'cnicBack', maxCount: 1 }, { name: 'selfie', maxCount: 1 }, { name: 'profilePicture', maxCount: 1 }]),
  ah(async (req, res) => {
    if (await db.one('SELECT Id FROM Providers WHERE UserId=@uid', { uid: req.user.Id })) {
      throw new ApiError(409, 'You are already registered as a provider', 'ALREADY_PROVIDER');
    }
    if (!req.user.Phone) throw bad('Please add your phone number in your profile before registering as a provider');
    const cnic = str(req.body.cnicNumber, { name: 'CNIC number' });
    if (!CNIC_RE.test(cnic)) throw bad('CNIC must be in the format 12345-1234567-1');
    if (await db.one('SELECT Id FROM Providers WHERE CnicNumber=@c', { c: cnic })) {
      throw new ApiError(409, 'This CNIC is already registered with another account', 'CNIC_EXISTS');
    }
    const categoryId = num(req.body.categoryId, { name: 'Service category', min: 1 });
    const cat = await db.one('SELECT Id FROM Categories WHERE Id=@id AND IsActive=1', { id: categoryId });
    if (!cat) throw bad('Selected service category is not available');
    const experience = oneOf(req.body.experience, EXPERIENCE, 'Experience');
    const location = str(req.body.serviceLocation, { name: 'Service location', min: 3, max: 200 });
    const description = str(req.body.description, { name: 'Description', min: 20, max: 1000 });
    const lat = num(req.body.latitude, { name: 'Latitude', min: -90, max: 90, required: false });
    const lng = num(req.body.longitude, { name: 'Longitude', min: -180, max: 180, required: false });
    if (req.body.acceptTerms !== 'true' && req.body.acceptTerms !== true) throw bad('You must accept the Provider Terms and Conditions');
    const f = req.files || {};
    for (const k of ['cnicFront', 'cnicBack', 'selfie']) if (!f[k]?.[0]) throw bad(`${k === 'selfie' ? 'Live selfie' : k === 'cnicFront' ? 'CNIC front image' : 'CNIC back image'} is required`);
    if (!f.profilePicture?.[0] && !req.user.ProfilePicture) throw bad('Profile picture is required');

    // upload first (private), then write DB rows in one transaction
    const paths = {
      CnicFront: await storage.save(f.cnicFront[0], 'docs'),
      CnicBack: await storage.save(f.cnicBack[0], 'docs'),
      Selfie: await storage.save(f.selfie[0], 'docs'),
    };
    const avatar = f.profilePicture?.[0] ? await storage.save(f.profilePicture[0], 'avatars') : null;
    const version = await currentTermsVersion('provider');

    try {
      await db.withTransaction(async (tx) => {
        const p = await tx.one(
          `INSERT INTO Providers (UserId, CnicNumber, CategoryId, Experience, ServiceLocation, Latitude, Longitude, Description)
           OUTPUT INSERTED.Id VALUES (@uid, @cnic, @cat, @exp, @loc, @lat, @lng, @desc)`,
          { uid: req.user.Id, cnic, cat: categoryId, exp: experience, loc: location, lat, lng, desc: description },
        );
        for (const [type, pth] of Object.entries(paths)) {
          await tx.query('INSERT INTO ProviderDocuments (ProviderId, DocType, BlobPath) VALUES (@pid, @t, @p)', { pid: p.Id, t: type, p: pth });
        }
        await tx.query(`INSERT INTO ProviderVerification (ProviderId, NewStatus, Reason) VALUES (@pid, 'Pending', 'Submitted for verification')`, { pid: p.Id });
        await tx.query('INSERT INTO Wallets (ProviderId) VALUES (@pid)', { pid: p.Id });
        await tx.query('INSERT INTO Ratings (ProviderId) VALUES (@pid)', { pid: p.Id });
        await tx.query(`INSERT INTO TermsAcceptance (UserId, Audience, Version) VALUES (@uid, 'provider', @v)`, { uid: req.user.Id, v: version });
        if (avatar) await tx.query('UPDATE Users SET ProfilePicture=@a WHERE Id=@uid', { a: avatar, uid: req.user.Id });
      });
    } catch (e) {
      for (const pth of Object.values(paths)) await storage.remove(pth);
      if (avatar) await storage.remove(avatar);
      throw e;
    }
    res.status(201).json({ user: await profile(req.user.Id) });
  }));

/* ======================= Own provider profile ======================= */
router.get('/me', loadProvider, ah(async (req, res) => {
  const p = req.provider;
  const s = await settings.getAll();
  const cat = await db.one('SELECT Id, Name, ProviderTopUpPrice FROM Categories WHERE Id=@id', { id: p.CategoryId });
  const wallet = await db.one('SELECT Balance, TotalEarnings, TotalCommission FROM Wallets WHERE ProviderId=@id', { id: p.Id });
  const stats = await db.one(
    `SELECT COUNT(*) AS Total,
       SUM(CASE WHEN Status='Pending' THEN 1 ELSE 0 END) AS Pending,
       SUM(CASE WHEN Status IN ('Accepted','InProgress') THEN 1 ELSE 0 END) AS Accepted,
       SUM(CASE WHEN Status='Completed' THEN 1 ELSE 0 END) AS Completed,
       SUM(CASE WHEN Status IN ('Cancelled','Rejected') THEN 1 ELSE 0 END) AS Cancelled
     FROM Orders WHERE ProviderId=@id`, { id: p.Id });
  const rating = await db.one('SELECT AverageRating, TotalReviews FROM Ratings WHERE ProviderId=@id', { id: p.Id });
  const lastDecision = await db.one('SELECT TOP 1 NewStatus, Reason, CreatedAt FROM ProviderVerification WHERE ProviderId=@id ORDER BY Id DESC', { id: p.Id });
  const activeUntil = p.ServiceActiveUntil ? new Date(p.ServiceActiveUntil) : null;
  const serviceActive = s.freeModeActive || Number(cat.ProviderTopUpPrice) === 0 || (activeUntil && activeUntil > new Date());
  const balance = Number(wallet?.Balance || 0);
  res.json({
    provider: {
      id: p.Id, status: p.Status, blockedUntil: p.BlockedUntil, categoryId: p.CategoryId, categoryName: cat.Name,
      experience: p.Experience, serviceLocation: p.ServiceLocation, latitude: p.Latitude, longitude: p.Longitude,
      description: p.Description, isAvailable: !!p.IsAvailable, cnicNumber: p.CnicNumber,
      lastDecision,
    },
    service: {
      topUpPrice: Number(cat.ProviderTopUpPrice),
      activeUntil: p.ServiceActiveUntil,
      active: !!serviceActive,
      freeMode: s.freeModeActive,
      freeModeUntil: s.FreeModeUntil || null,
      activationDays: Number(s.ServiceActivationDays || 30),
    },
    wallet: {
      balance,
      totalEarnings: Number(wallet?.TotalEarnings || 0),
      totalCommission: Number(wallet?.TotalCommission || 0),
      commissionDue: balance < 0 ? -balance : 0,
      commissionPercent: s.freeModeActive ? 0 : s.CommissionPercent,
    },
    stats: {
      total: stats.Total || 0, pending: stats.Pending || 0, accepted: stats.Accepted || 0,
      completed: stats.Completed || 0, cancelled: stats.Cancelled || 0,
    },
    rating: { average: Number(rating?.AverageRating || 0), total: rating?.TotalReviews || 0 },
  });
}));

router.put('/me', loadProvider, ah(async (req, res) => {
  const b = req.body;
  const isAvailable = b.isAvailable === undefined ? null : (b.isAvailable === true || b.isAvailable === 'true' ? 1 : 0);
  const loc = str(b.serviceLocation, { name: 'Service location', min: 3, max: 200, required: false });
  const desc = str(b.description, { name: 'Description', min: 20, max: 1000, required: false });
  const exp = b.experience ? oneOf(b.experience, EXPERIENCE, 'Experience') : null;
  const lat = num(b.latitude, { name: 'Latitude', min: -90, max: 90, required: false });
  const lng = num(b.longitude, { name: 'Longitude', min: -180, max: 180, required: false });
  await db.query(
    `UPDATE Providers SET IsAvailable=COALESCE(@isAvailable, IsAvailable), ServiceLocation=COALESCE(@loc, ServiceLocation),
       Description=COALESCE(@desc, Description), Experience=COALESCE(@exp, Experience),
       Latitude=COALESCE(@lat, Latitude), Longitude=COALESCE(@lng, Longitude), UpdatedAt=SYSUTCDATETIME()
     WHERE Id=@id`,
    { isAvailable, loc, desc, exp, lat, lng, id: req.provider.Id },
  );
  res.json({ ok: true });
}));

/* Pay the category's top-up price from the wallet to activate the service (skipped in free mode). */
router.post('/me/activate-service', loadProvider, requireApprovedProvider, ah(async (req, res) => {
  const s = await settings.getAll();
  const days = Number(s.ServiceActivationDays || 30);
  const result = await db.withTransaction(async (tx) => {
    const p = await tx.one('SELECT p.Id, p.ServiceActiveUntil, c.ProviderTopUpPrice, c.Name FROM Providers p JOIN Categories c ON c.Id=p.CategoryId WHERE p.Id=@id', { id: req.provider.Id });
    const price = Number(p.ProviderTopUpPrice);
    if (s.freeModeActive || price === 0) return { charged: 0, message: 'Free mode is on — no activation fee is needed right now.' };
    const w = await tx.one('SELECT Balance FROM Wallets WITH (UPDLOCK) WHERE ProviderId=@id', { id: p.Id });
    if (Number(w.Balance) < price) {
      throw new ApiError(402, `Insufficient wallet balance. You need PKR ${price.toLocaleString()} to activate ${p.Name}. Please top up your wallet.`, 'INSUFFICIENT_BALANCE');
    }
    const after = Number(w.Balance) - price;
    await tx.query('UPDATE Wallets SET Balance=@after, UpdatedAt=SYSUTCDATETIME() WHERE ProviderId=@id', { after, id: p.Id });
    await tx.query(
      `INSERT INTO WalletTransactions (ProviderId, Type, Amount, BalanceAfter, RefType, Note)
       VALUES (@id, 'ServiceActivation', @amt, @after, 'Category', @note)`,
      { id: p.Id, amt: -price, after, note: `${p.Name} activation for ${days} days` },
    );
    const updated = await tx.one(
      `UPDATE Providers SET ServiceActiveUntil = DATEADD(DAY, @days,
          CASE WHEN ServiceActiveUntil > SYSUTCDATETIME() THEN ServiceActiveUntil ELSE SYSUTCDATETIME() END)
       OUTPUT INSERTED.ServiceActiveUntil WHERE Id=@id`, { days, id: p.Id });
    return { charged: price, activeUntil: updated.ServiceActiveUntil, message: `${p.Name} activated for ${days} days.` };
  });
  res.json(result);
}));

/* ---------- provider's own priced services ---------- */
router.get('/me/services', loadProvider, ah(async (req, res) => {
  res.json({ services: await db.query('SELECT * FROM Services WHERE ProviderId=@id ORDER BY Id DESC', { id: req.provider.Id }) });
}));
router.post('/me/services', loadProvider, ah(async (req, res) => {
  const title = str(req.body.title, { name: 'Service title', min: 2, max: 120 });
  const price = num(req.body.price, { name: 'Price', min: 0, max: 100000000 });
  const unit = str(req.body.unit, { name: 'Unit', max: 30, required: false }) || 'per job';
  const row = await db.one('INSERT INTO Services (ProviderId, Title, Price, Unit) OUTPUT INSERTED.* VALUES (@pid, @title, @price, @unit)', { pid: req.provider.Id, title, price, unit });
  res.status(201).json({ service: row });
}));
router.put('/me/services/:id', loadProvider, ah(async (req, res) => {
  const title = str(req.body.title, { name: 'Service title', min: 2, max: 120 });
  const price = num(req.body.price, { name: 'Price', min: 0, max: 100000000 });
  const unit = str(req.body.unit, { name: 'Unit', max: 30, required: false }) || 'per job';
  const isActive = req.body.isActive === false ? 0 : 1;
  const row = await db.one('UPDATE Services SET Title=@title, Price=@price, Unit=@unit, IsActive=@isActive OUTPUT INSERTED.* WHERE Id=@id AND ProviderId=@pid',
    { title, price, unit, isActive, id: Number(req.params.id), pid: req.provider.Id });
  if (!row) throw notFound('Service not found');
  res.json({ service: row });
}));
router.delete('/me/services/:id', loadProvider, ah(async (req, res) => {
  await db.query('DELETE FROM Services WHERE Id=@id AND ProviderId=@pid', { id: Number(req.params.id), pid: req.provider.Id });
  res.json({ ok: true });
}));

/* ======================= Customer search ======================= */
router.get('/', ah(async (req, res) => {
  const s = await settings.getAll();
  const q = req.query;
  const params = { free: s.freeModeActive ? 1 : 0, self: req.user.Id };
  const where = [ELIGIBLE_SQL, 'p.UserId <> @self'];
  if (q.categoryId) { where.push('p.CategoryId=@cat'); params.cat = Number(q.categoryId); }
  if (q.q) { where.push('(u.FullName LIKE @q OR c.Name LIKE @q OR p.Description LIKE @q)'); params.q = `%${String(q.q).slice(0, 50)}%`; }
  if (q.location) { where.push('p.ServiceLocation LIKE @loc'); params.loc = `%${String(q.location).slice(0, 80)}%`; }
  if (q.experience && EXPERIENCE.includes(q.experience)) { where.push('p.Experience=@exp'); params.exp = q.experience; }
  if (q.minRating) { where.push('ISNULL(r.AverageRating,0) >= @minr'); params.minr = Number(q.minRating); }
  if (q.available === 'true') where.push('p.IsAvailable=1');
  let distance = 'CAST(NULL AS FLOAT)';
  const lat = Number(q.lat); const lng = Number(q.lng);
  if (Number.isFinite(lat) && Number.isFinite(lng) && q.lat !== undefined) {
    params.lat = lat; params.lng = lng;
    distance = `CASE WHEN p.Latitude IS NULL THEN NULL ELSE 6371 * ACOS(
        CASE WHEN COS(RADIANS(@lat))*COS(RADIANS(p.Latitude))*COS(RADIANS(p.Longitude)-RADIANS(@lng)) + SIN(RADIANS(@lat))*SIN(RADIANS(p.Latitude)) > 1 THEN 1
             ELSE COS(RADIANS(@lat))*COS(RADIANS(p.Latitude))*COS(RADIANS(p.Longitude)-RADIANS(@lng)) + SIN(RADIANS(@lat))*SIN(RADIANS(p.Latitude)) END) END`;
  }
  const sort = {
    top: 'Rating DESC, Reviews DESC',
    nearby: 'CASE WHEN DistanceKm IS NULL THEN 1 ELSE 0 END, DistanceKm',
    experience: "CASE Experience WHEN 'More than 10 years' THEN 5 WHEN '5-10 years' THEN 4 WHEN '3-5 years' THEN 3 WHEN '1-3 years' THEN 2 ELSE 1 END DESC",
    recommended: 'IsAvailable DESC, Rating * LOG(Reviews + 2) DESC',
  }[q.sort] || 'IsAvailable DESC, Rating DESC';
  const limit = Math.min(Number(q.limit) || 30, 50);
  const rows = await db.query(
    `SELECT * FROM (
       SELECT p.Id, u.FullName, u.ProfilePicture, c.Name AS CategoryName, p.CategoryId, p.Experience,
         p.ServiceLocation, CAST(p.IsAvailable AS INT) AS IsAvailable,
         CAST(ISNULL(r.AverageRating,0) AS FLOAT) AS Rating, ISNULL(r.TotalReviews,0) AS Reviews,
         ${distance} AS DistanceKm,
         (SELECT MIN(Price) FROM Services sv WHERE sv.ProviderId=p.Id AND sv.IsActive=1) AS StartingPrice
       FROM Providers p JOIN Users u ON u.Id=p.UserId JOIN Categories c ON c.Id=p.CategoryId
       LEFT JOIN Ratings r ON r.ProviderId=p.Id
       WHERE ${where.join(' AND ')}
     ) x
     ORDER BY ${sort}
     OFFSET 0 ROWS FETCH NEXT ${limit} ROWS ONLY`,
    params,
  );
  res.json({ providers: rows });
}));

router.get('/:id', ah(async (req, res) => {
  const id = Number(req.params.id);
  const s = await settings.getAll();
  const p = await db.one(
    `SELECT p.Id, u.FullName, u.ProfilePicture, c.Name AS CategoryName, p.CategoryId, p.Experience, p.ServiceLocation,
       p.Description, p.IsAvailable, ISNULL(r.AverageRating,0) AS Rating, ISNULL(r.TotalReviews,0) AS Reviews, u.CreatedAt AS MemberSince,
       CASE WHEN ${ELIGIBLE_SQL} THEN 1 ELSE 0 END AS CanBook,
       (SELECT COUNT(*) FROM Orders o WHERE o.ProviderId=p.Id AND o.Status='Completed') AS CompletedJobs
     FROM Providers p JOIN Users u ON u.Id=p.UserId JOIN Categories c ON c.Id=p.CategoryId
     LEFT JOIN Ratings r ON r.ProviderId=p.Id WHERE p.Id=@id AND p.Status='Approved'`,
    { id, free: s.freeModeActive ? 1 : 0 },
  );
  if (!p) throw notFound('Provider not found');
  const services = await db.query('SELECT Id, Title, Price, Unit FROM Services WHERE ProviderId=@id AND IsActive=1 ORDER BY Price', { id });
  const reviews = await db.query(
    `SELECT TOP 20 rv.Stars, rv.Comment, rv.CreatedAt, u.FullName AS CustomerName
     FROM Reviews rv JOIN Users u ON u.Id=rv.CustomerId WHERE rv.ProviderId=@id ORDER BY rv.Id DESC`, { id });
  res.json({ provider: { ...p, CanBook: !!p.CanBook }, services, reviews });
}));

module.exports = router;
