const express = require('express');
const router = express.Router();
const { authenticate } = require('../middleware/auth');
const { uploadAvatar, uploadImage, uploadVideo, uploadAudio, uploadMultiple } = require('../middleware/upload');
const path = require('path');
const fs = require('fs');
const { maybeUploadAndReturnUrl, getStorageDriver } = require('../services/storage');

// UUID生成函数（不依赖uuid包）
function uuidv4() {
  return 'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replace(/[xy]/g, function(c) {
    const r = Math.random() * 16 | 0;
    const v = c === 'x' ? r : (r & 0x3 | 0x8);
    return v.toString(16);
  });
}

// 上传头像
router.post('/avatar', authenticate, uploadAvatar, (req, res) => {
  try {
    console.log('📸 [Backend] 收到头像上传请求');
    console.log('📸 [Backend] 用户ID:', req.user.id);
    
    if (!req.file) {
      console.log('📸 [Backend] ❌ 没有文件');
      return res.status(400).json({ error: '请选择要上传的文件' });
    }

    console.log('📸 [Backend] 文件信息:');
    console.log('📸 [Backend]   - 原始名称:', req.file.originalname);
    console.log('📸 [Backend]   - 保存名称:', req.file.filename);
    console.log('📸 [Backend]   - 文件大小:', req.file.size, 'bytes');
    console.log('📸 [Backend]   - MIME类型:', req.file.mimetype);
    console.log('📸 [Backend]   - 保存路径:', req.file.path);

    // 返回 URL：优先 COS（如已开启），否则本地 /uploads
    const protocol = req.protocol;
    const host = req.get('host');
    const localUrl = `${protocol}://${host}/uploads/avatars/${req.file.filename}`;
    
    (async () => {
      let url = localUrl;
      try {
        const cosUrl = await maybeUploadAndReturnUrl({ kind: 'avatars', file: req.file });
        if (cosUrl) {
          url = cosUrl;
          // COS 成功后清理本地文件（可选）
          fs.unlink(req.file.path, () => {});
        }
      } catch (e) {
        console.error('📸 [Backend] ⚠️ COS上传失败，回退本地存储:', e.message || e);
      }

      console.log('📸 [Backend] ✅ 头像上传成功');
      console.log('📸 [Backend] storage=', getStorageDriver(), 'url=', url);

      res.json({
        message: '头像上传成功',
        url,
        filename: req.file.filename
      });
    })();
  } catch (error) {
    console.error('📸 [Backend] ❌ 上传头像错误:', error);
    res.status(500).json({ error: '上传头像失败' });
  }
});

// 上传图片
router.post('/image', authenticate, uploadImage, (req, res) => {
  try {
    if (!req.file) {
      return res.status(400).json({ error: '请选择要上传的图片' });
    }

    const protocol = req.protocol;
    const host = req.get('host');
    const localUrl = `${protocol}://${host}/uploads/images/${req.file.filename}`;

    (async () => {
      let url = localUrl;
      try {
        const cosUrl = await maybeUploadAndReturnUrl({ kind: 'images', file: req.file });
        if (cosUrl) {
          url = cosUrl;
          fs.unlink(req.file.path, () => {});
        }
      } catch (e) {
        console.error('上传图片 COS失败，回退本地:', e.message || e);
      }

      res.json({
        message: '图片上传成功',
        url,
        filename: req.file.filename,
        size: req.file.size,
        mimetype: req.file.mimetype
      });
    })();
  } catch (error) {
    console.error('上传图片错误:', error);
    res.status(500).json({ error: '上传图片失败' });
  }
});

// 上传视频
router.post('/video', authenticate, uploadVideo, (req, res) => {
  try {
    if (!req.file) {
      return res.status(400).json({ error: '请选择要上传的视频' });
    }

    const protocol = req.protocol;
    const host = req.get('host');
    const localUrl = `${protocol}://${host}/uploads/videos/${req.file.filename}`;

    (async () => {
      let url = localUrl;
      try {
        const cosUrl = await maybeUploadAndReturnUrl({ kind: 'videos', file: req.file });
        if (cosUrl) {
          url = cosUrl;
          fs.unlink(req.file.path, () => {});
        }
      } catch (e) {
        console.error('上传视频 COS失败，回退本地:', e.message || e);
      }

      res.json({
        message: '视频上传成功',
        url,
        filename: req.file.filename,
        size: req.file.size,
        mimetype: req.file.mimetype
      });
    })();
  } catch (error) {
    console.error('上传视频错误:', error);
    res.status(500).json({ error: '上传视频失败' });
  }
});

// 上传语音
router.post('/audio', authenticate, uploadAudio, (req, res) => {
  try {
    if (!req.file) {
      return res.status(400).json({ error: '请选择要上传的语音' });
    }

    const protocol = req.protocol;
    const host = req.get('host');
    const localUrl = `${protocol}://${host}/uploads/audio/${req.file.filename}`;

    (async () => {
      let url = localUrl;
      try {
        const cosUrl = await maybeUploadAndReturnUrl({ kind: 'audio', file: req.file });
        if (cosUrl) {
          url = cosUrl;
          fs.unlink(req.file.path, () => {});
        }
      } catch (e) {
        console.error('上传语音 COS失败，回退本地:', e.message || e);
      }

      res.json({
        message: '语音上传成功',
        url,
        filename: req.file.filename,
        size: req.file.size,
        mimetype: req.file.mimetype
      });
    })();
  } catch (error) {
    console.error('上传语音错误:', error);
    res.status(500).json({ error: '上传语音失败' });
  }
});

// 批量上传（用于朋友圈多图）
router.post('/multiple', authenticate, uploadMultiple, (req, res) => {
  try {
    if (!req.files || req.files.length === 0) {
      return res.status(400).json({ error: '请选择要上传的文件' });
    }

    const protocol = req.protocol;
    const host = req.get('host');

    (async () => {
      const out = [];
      for (const file of req.files) {
        const localUrl = `${protocol}://${host}/uploads/images/${file.filename}`;
        let url = localUrl;
        try {
          const cosUrl = await maybeUploadAndReturnUrl({ kind: 'images', file });
          if (cosUrl) {
            url = cosUrl;
            fs.unlink(file.path, () => {});
          }
        } catch (e) {
          console.error('批量上传 COS失败，回退本地:', e.message || e);
        }
        out.push({ url, filename: file.filename, size: file.size, mimetype: file.mimetype });
      }

      res.json({
        message: '文件上传成功',
        files: out
      });
    })();
  } catch (error) {
    console.error('批量上传错误:', error);
    res.status(500).json({ error: '批量上传失败' });
  }
});

module.exports = router;
