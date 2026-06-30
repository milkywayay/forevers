const fs = require('fs');
const path = require('path');

function getStorageDriver() {
  return (process.env.STORAGE_DRIVER || 'local').toLowerCase();
}

function buildCosUrl({ baseUrl, bucket, region, key }) {
  if (baseUrl) {
    return `${baseUrl.replace(/\/+$/, '')}/${key}`;
  }
  // 默认 COS 访问域名
  return `https://${bucket}.cos.${region}.myqcloud.com/${key}`;
}

function buildCosKey(kind, filename) {
  const prefix = (process.env.COS_PREFIX || 'message_cosmicps').replace(/^\/+|\/+$/g, '');
  const safeKind = kind.replace(/[^a-z0-9_-]/gi, '');
  return `${prefix}/${safeKind}/${filename}`;
}

async function uploadToCosFromPath({ kind, localPath, filename, contentType }) {
  const COS = require('cos-nodejs-sdk-v5');

  const SecretId = process.env.COS_SECRET_ID;
  const SecretKey = process.env.COS_SECRET_KEY;
  const Bucket = process.env.COS_BUCKET;
  const Region = process.env.COS_REGION;
  const BaseUrl = process.env.COS_BASE_URL; // 可选：绑定了自定义域名/CDN
  const Acl = process.env.COS_ACL || 'public-read'; // 常见：public-read / private

  if (!SecretId || !SecretKey || !Bucket || !Region) {
    throw new Error('COS 配置缺失：需要 COS_SECRET_ID/COS_SECRET_KEY/COS_BUCKET/COS_REGION');
  }

  const cos = new COS({ SecretId, SecretKey });
  const key = buildCosKey(kind, filename);

  await new Promise((resolve, reject) => {
    cos.putObject(
      {
        Bucket,
        Region,
        Key: key,
        Body: fs.createReadStream(localPath),
        ContentType: contentType || undefined,
        ACL: Acl || undefined,
      },
      (err) => {
        if (err) return reject(err);
        resolve();
      }
    );
  });

  return {
    key,
    url: buildCosUrl({ baseUrl: BaseUrl, bucket: Bucket, region: Region, key }),
  };
}

async function maybeUploadAndReturnUrl({ kind, file }) {
  // file: multer diskStorage 输出
  // { path, filename, mimetype, size, ... }
  const driver = getStorageDriver();

  if (driver !== 'cos') {
    return null;
  }

  const uploaded = await uploadToCosFromPath({
    kind,
    localPath: file.path,
    filename: file.filename,
    contentType: file.mimetype,
  });

  return uploaded.url;
}

module.exports = {
  getStorageDriver,
  buildCosKey,
  uploadToCosFromPath,
  maybeUploadAndReturnUrl,
};

