'use strict';
/**
 * Private file storage.
 *  - Azure Blob Storage when AZURE_STORAGE_CONNECTION_STRING is set (private container, no public access)
 *  - Local ./uploads folder otherwise (demo / development)
 * Files are NEVER served directly; they go through the authenticated /api/files route.
 */
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const config = require('../config');

// Vercel's disk is read-only except /tmp (and /tmp is wiped often): use Azure Blob Storage there.
const LOCAL_ROOT = process.env.UPLOAD_DIR
  || (process.env.VERCEL ? path.join('/tmp', 'uploads') : path.join(__dirname, '..', '..', 'uploads'));
const ALLOWED = { 'image/jpeg': 'jpg', 'image/png': 'png', 'image/webp': 'webp', 'image/heic': 'heic' };
const FOLDERS = ['avatars', 'docs', 'orders', 'chat', 'receipts', 'complaints', 'qr'];

let containerClient = null;
function blob() {
  if (!config.storage.connectionString) return null;
  if (!containerClient) {
    const { BlobServiceClient } = require('@azure/storage-blob');
    containerClient = BlobServiceClient.fromConnectionString(config.storage.connectionString)
      .getContainerClient(config.storage.container);
  }
  return containerClient;
}

async function init() {
  const c = blob();
  if (c) {
    await c.createIfNotExists(); // private by default (no "access" option = no public access)
    console.log(`[storage] Azure Blob container "${config.storage.container}" ready`);
  } else {
    fs.mkdirSync(LOCAL_ROOT, { recursive: true });
    console.log(`[storage] Using local folder ${LOCAL_ROOT} (demo mode)`);
  }
}

/** Saves a multer file object. Returns the stored path, e.g. "docs/9f...e1.jpg". */
async function save(file, folder) {
  if (!FOLDERS.includes(folder)) throw new Error('Invalid folder');
  if (!file || !file.buffer) throw new Error('File missing');
  let mime = file.mimetype;
  // Some Android pickers send application/octet-stream — sniff the magic bytes.
  if (!ALLOWED[mime]) {
    const b = file.buffer;
    if (b[0] === 0xff && b[1] === 0xd8) mime = 'image/jpeg';
    else if (b[0] === 0x89 && b[1] === 0x50) mime = 'image/png';
    else if (b.slice(8, 12).toString() === 'WEBP') mime = 'image/webp';
  }
  const ext = ALLOWED[mime];
  if (!ext) {
    const e = new Error('Only JPG, PNG, WEBP or HEIC images are allowed');
    e.status = 400;
    throw e;
  }
  const name = `${folder}/${crypto.randomUUID()}.${ext}`;
  const c = blob();
  if (c) {
    await c.getBlockBlobClient(name).uploadData(file.buffer, { blobHTTPHeaders: { blobContentType: mime } });
  } else {
    const full = path.join(LOCAL_ROOT, name);
    fs.mkdirSync(path.dirname(full), { recursive: true });
    fs.writeFileSync(full, file.buffer);
  }
  return name;
}

/** Returns { stream, contentType } or null. */
async function read(name) {
  if (!/^[a-z]+\/[0-9a-f-]{36}\.(jpg|png|webp|heic)$/.test(name)) return null;
  const c = blob();
  if (c) {
    try {
      const r = await c.getBlobClient(name).download();
      return { stream: r.readableStreamBody, contentType: r.contentType };
    } catch (_) { return null; }
  }
  const full = path.join(LOCAL_ROOT, name);
  if (!fs.existsSync(full)) return null;
  const ext = path.extname(full).slice(1);
  const ct = Object.entries(ALLOWED).find(([, e]) => e === ext)?.[0] || 'application/octet-stream';
  return { stream: fs.createReadStream(full), contentType: ct };
}

async function remove(name) {
  if (!name) return;
  const c = blob();
  try {
    if (c) await c.deleteBlob(name);
    else fs.rmSync(path.join(LOCAL_ROOT, name), { force: true });
  } catch (_) { /* ignore */ }
}

module.exports = { init, save, read, remove };
