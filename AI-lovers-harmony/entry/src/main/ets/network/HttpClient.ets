import { http } from '@kit.NetworkKit';
import { fileIo } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { ApiConfig } from '../common/ApiConfig';
import { Prefs } from '../common/Prefs';

export interface ApiEnvelope<T> {
  success?: boolean;
  data?: T;
  error?: string;
  message?: string;
}

/** 允许传入具体 interface；ArkTS 下勿用匿名 object + Record 推断 */
export type RequestBody = object;

export interface MultipartFile {
  fieldName: string;
  filePath: string;
  fileName: string;
  mimeType: string;
}

export class HttpClient {
  static async request<T>(method: http.RequestMethod, path: string, body?: object): Promise<T> {
    const request = http.createHttp();
    const token = Prefs.getToken();
    const headers: Record<string, string> = {
      'Content-Type': 'application/json',
      'Accept': 'application/json'
    };
    if (token.length > 0) {
      headers['Authorization'] = `Bearer ${token}`;
    }
    try {
      const options: http.HttpRequestOptions = {
        method: method,
        header: headers,
        connectTimeout: ApiConfig.TIMEOUT,
        readTimeout: ApiConfig.TIMEOUT,
        expectDataType: http.HttpDataType.STRING
      };
      if (body) {
        options.extraData = JSON.stringify(body);
      }
      const response = await request.request(`${ApiConfig.API_BASE}${path}`, options);
      return HttpClient.parse<T>(response.responseCode, `${response.result}`);
    } catch (error) {
      const message = error instanceof Error ? error.message : '网络请求失败';
      throw new Error(message);
    } finally {
      request.destroy();
    }
  }

  static get<T>(path: string): Promise<T> {
    return HttpClient.request<T>(http.RequestMethod.GET, path);
  }

  static post<T>(path: string, body?: object): Promise<T> {
    return HttpClient.request<T>(http.RequestMethod.POST, path, body);
  }

  static put<T>(path: string, body?: object): Promise<T> {
    return HttpClient.request<T>(http.RequestMethod.PUT, path, body);
  }

  static delete<T>(path: string): Promise<T> {
    return HttpClient.request<T>(http.RequestMethod.DELETE, path);
  }

  static async upload<T>(path: string, file: MultipartFile, fields?: Record<string, string>): Promise<T> {
    const boundary = `----AILovers${Date.now()}`;
    let text = '';
    if (fields) {
      const keys = Object.keys(fields);
      for (let i = 0; i < keys.length; i++) {
        const key = keys[i];
        text += `--${boundary}\r\nContent-Disposition: form-data; name="${key}"\r\n\r\n${fields[key]}\r\n`;
      }
    }
    text += `--${boundary}\r\nContent-Disposition: form-data; name="${file.fieldName}"; filename="${file.fileName}"\r\nContent-Type: ${file.mimeType}\r\n\r\n`;

    const encoder = new util.TextEncoder();
    const prefix = encoder.encodeInto(text);
    const suffix = encoder.encodeInto(`\r\n--${boundary}--\r\n`);
    const descriptor = fileIo.openSync(file.filePath, fileIo.OpenMode.READ_ONLY);
    const stat = fileIo.statSync(file.filePath);
    const bytes = new ArrayBuffer(stat.size);
    fileIo.readSync(descriptor.fd, bytes);
    fileIo.closeSync(descriptor);

    const payload = new Uint8Array(prefix.byteLength + bytes.byteLength + suffix.byteLength);
    payload.set(prefix, 0);
    payload.set(new Uint8Array(bytes), prefix.byteLength);
    payload.set(suffix, prefix.byteLength + bytes.byteLength);

    const request = http.createHttp();
    const headers: Record<string, string> = {
      'Content-Type': `multipart/form-data; boundary=${boundary}`
    };
    const token = Prefs.getToken();
    if (token.length > 0) {
      headers['Authorization'] = `Bearer ${token}`;
    }
    try {
      const response = await request.request(`${ApiConfig.API_BASE}${path}`, {
        method: http.RequestMethod.POST,
        header: headers,
        extraData: payload.buffer,
        connectTimeout: ApiConfig.TIMEOUT,
        readTimeout: ApiConfig.TIMEOUT,
        expectDataType: http.HttpDataType.STRING
      });
      return HttpClient.parse<T>(response.responseCode, `${response.result}`);
    } catch (error) {
      throw new Error(error instanceof Error ? error.message : '上传失败');
    } finally {
      request.destroy();
    }
  }

  /**
   * 统一解析：
   * 1) {success,data,error} 信封
   * 2) 后端直出 JSON（无 success 字段）
   */
  private static parse<T>(code: number, raw: string): T {
    let envelope: ApiEnvelope<T>;
    try {
      envelope = JSON.parse(raw) as ApiEnvelope<T>;
    } catch (_) {
      throw new Error(`服务响应无效 (${code})`);
    }
    if (code < 200 || code >= 300) {
      throw new Error(envelope.error || envelope.message || `请求失败 (${code})`);
    }
    if (envelope.success === false) {
      throw new Error(envelope.error || envelope.message || '请求失败');
    }
    if (envelope.success === true && envelope.data !== undefined) {
      return envelope.data;
    }
    return envelope as Object as T;
  }
}
