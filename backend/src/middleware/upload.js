const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const multer = require('multer');
const env = require('../config/env');

const uploadRoot = path.resolve(__dirname, '../../uploads');
const audioDir = path.join(uploadRoot, 'audio');
const videoDir = path.join(uploadRoot, 'video');

for (const dir of [uploadRoot, audioDir, videoDir]) {
  fs.mkdirSync(dir, { recursive: true });
}

const ALLOWED_AUDIO_MIMES = new Set([
  'audio/mpeg',
  'audio/mp3',
  'audio/mp4',
  'audio/aac',
  'audio/m4a',
  'audio/x-m4a',
  'audio/wav',
  'audio/x-wav',
  'audio/ogg',
  'audio/webm',
  'audio/3gpp',
]);

const ALLOWED_VIDEO_MIMES = new Set([
  'video/mp4',
  'video/quicktime',
  'video/webm',
  'video/3gpp',
  'video/x-matroska',
]);

function resolveMediaCategory(mimetype, originalname = '') {
  const lowerMime = (mimetype || '').toLowerCase();
  const ext = path.extname(originalname).toLowerCase();

  if (
    ALLOWED_VIDEO_MIMES.has(lowerMime) ||
    ['.mp4', '.mov', '.webm', '.3gp', '.mkv'].includes(ext)
  ) {
    return 'video';
  }
  if (
    ALLOWED_AUDIO_MIMES.has(lowerMime) ||
    ['.mp3', '.m4a', '.aac', '.wav', '.ogg', '.opus'].includes(ext)
  ) {
    return 'audio';
  }
  return null;
}

const storage = multer.diskStorage({
  destination: (req, file, cb) => {
    const category = resolveMediaCategory(file.mimetype, file.originalname);
    if (category === 'video') return cb(null, videoDir);
    if (category === 'audio') return cb(null, audioDir);
    return cb(new Error('Unsupported media format. Upload audio or video only.'));
  },
  filename: (req, file, cb) => {
    const ext = path.extname(file.originalname) || '.bin';
    const unique = `${Date.now()}-${crypto.randomBytes(6).toString('hex')}${ext}`;
    cb(null, unique);
  },
});

function fileFilter(req, file, cb) {
  const category = resolveMediaCategory(file.mimetype, file.originalname);
  if (!category) {
    return cb(new Error('Only audio or video help messages are allowed.'));
  }
  return cb(null, true);
}

const uploadHelpMedia = multer({
  storage,
  fileFilter,
  limits: {
    fileSize: env.maxUploadSizeMb * 1024 * 1024,
  },
});

module.exports = {
  uploadRoot,
  uploadHelpMedia,
  resolveMediaCategory,
};
