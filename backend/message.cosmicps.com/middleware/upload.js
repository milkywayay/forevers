const multer = require('multer');
const path = require('path');
const fs = require('fs');
const crypto = require('crypto');

// 生成UUID v4
function uuidv4() {
  return 'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replace(/[xy]/g, function(c) {
    const r = Math.random() * 16 | 0;
    const v = c === 'x' ? r : (r & 0x3 | 0x8);
    return v.toString(16);
  });
}

// 确保上传目录存在
const uploadDir = path.join(__dirname, '../uploads');
const avatarDir = path.join(uploadDir, 'avatars');
const imageDir = path.join(uploadDir, 'images');
const videoDir = path.join(uploadDir, 'videos');
const audioDir = path.join(uploadDir, 'audio');

[uploadDir, avatarDir, imageDir, videoDir, audioDir].forEach(dir => {
  if (!fs.existsSync(dir)) {
    fs.mkdirSync(dir, { recursive: true });
  }
});

// 配置文件存储
const storage = multer.diskStorage({
  destination: (req, file, cb) => {
    if (file.fieldname === 'avatar') {
      cb(null, avatarDir);
    } else if (file.fieldname === 'image') {
      cb(null, imageDir);
    } else if (file.fieldname === 'video') {
      cb(null, videoDir);
    } else if (file.fieldname === 'audio') {
      cb(null, audioDir);
    } else {
      cb(null, uploadDir);
    }
  },
  filename: (req, file, cb) => {
    const ext = path.extname(file.originalname);
    const filename = `${uuidv4()}${ext}`;
    cb(null, filename);
  }
});

// 文件过滤器
const fileFilter = (req, file, cb) => {
  const allowedImageTypes = ['image/jpeg', 'image/jpg', 'image/png', 'image/gif', 'image/webp'];
  const allowedVideoTypes = ['video/mp4', 'video/quicktime', 'video/x-msvideo'];
  const allowedAudioTypes = [
    'audio/m4a', 'audio/mp4', 'audio/aac', 'audio/x-m4a',
    'audio/mpeg', 'audio/wav', 'audio/x-wav', 'audio/webm', 'application/octet-stream'
  ];

  if (file.fieldname === 'avatar' || file.fieldname === 'image') {
    if (allowedImageTypes.includes(file.mimetype)) {
      cb(null, true);
    } else {
      cb(new Error('只支持 JPEG, PNG, GIF, WebP 格式的图片'), false);
    }
  } else if (file.fieldname === 'video') {
    if (allowedVideoTypes.includes(file.mimetype)) {
      cb(null, true);
    } else {
      cb(new Error('只支持 MP4, MOV, AVI 格式的视频'), false);
    }
  } else if (file.fieldname === 'audio') {
    if (allowedAudioTypes.includes(file.mimetype)) {
      cb(null, true);
    } else {
      cb(new Error('不支持的音频格式'), false);
    }
  } else {
    cb(null, true);
  }
};

// 创建multer实例
const upload = multer({
  storage: storage,
  fileFilter: fileFilter,
  limits: {
    fileSize: 50 * 1024 * 1024 // 50MB
  }
});

// 导出不同的上传中间件
module.exports = {
  uploadAvatar: upload.single('avatar'),
  uploadImage: upload.single('image'),
  uploadVideo: upload.single('video'),
  uploadAudio: upload.single('audio'),
  uploadMultiple: upload.array('files', 9), // 最多9个文件
  uploadFields: upload.fields([
    { name: 'avatar', maxCount: 1 },
    { name: 'images', maxCount: 9 },
    { name: 'video', maxCount: 1 }
  ])
};
