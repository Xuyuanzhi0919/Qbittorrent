import { http } from '@kit.NetworkKit';
import { AppConstants } from '../common/constants/AppConstants';
import { ApiResult } from '../model/ApiResult';
import { Logger } from '../common/utils/Logger';

export class HttpClient {
  private baseUrl: string = '';
  private sid: string = '';
  private sidCookieName: string = 'SID';
  private apiKey: string = '';
  private origin: string = '';
  private static instance: HttpClient | null = null;

  static getInstance(): HttpClient {
    if (HttpClient.instance === null) {
      HttpClient.instance = new HttpClient();
    }
    return HttpClient.instance;
  }

  setBaseUrl(url: string): void {
    if (url.endsWith('/')) {
      this.baseUrl = url.substring(0, url.length - 1);
    } else {
      this.baseUrl = url;
    }
    this.origin = this.extractOrigin(this.baseUrl);
  }

  getBaseUrl(): string {
    return this.baseUrl;
  }

  setSid(sid: string): void {
    this.sid = sid;
    this.sidCookieName = 'SID';
  }

  getSid(): string {
    return this.sid;
  }

  setApiKey(apiKey: string): void {
    this.apiKey = apiKey;
  }

  clearApiKey(): void {
    this.apiKey = '';
  }

  clearAuth(): void {
    this.sid = '';
    this.sidCookieName = 'SID';
    this.apiKey = '';
  }

  clearSid(): void {
    this.sid = '';
    this.sidCookieName = 'SID';
  }

  async get(path: string): Promise<ApiResult<string>> {
    const url: string = this.baseUrl + path;
    const request: http.HttpRequest = http.createHttp();
    try {
      const response: http.HttpResponse = await request.request(url, {
        method: http.RequestMethod.GET,
        header: this.buildHeaders(),
        connectTimeout: AppConstants.HTTP_TIMEOUT,
        readTimeout: AppConstants.HTTP_TIMEOUT,
      });
      const code: number = response.responseCode as number;
      if (code === 401 || code === 403) {
        Logger.warn('GET ' + path + ' auth failed: ' + code);
      }
      return this.handleResponse(response);
    } catch (err) {
      Logger.error('GET error (' + path + '): ' + JSON.stringify(err));
      return ApiResult.fail<string>('网络请求失败');
    } finally {
      request.destroy();
    }
  }

  async post(path: string, params: Record<string, string>): Promise<ApiResult<string>> {
    const url: string = this.baseUrl + path;
    const request: http.HttpRequest = http.createHttp();
    try {
      const body: string = this.encodeFormData(params);
      const headers: Record<string, string> = this.buildHeaders();
      const options: http.HttpRequestOptions = {
        method: http.RequestMethod.POST,
        header: headers,
        connectTimeout: AppConstants.HTTP_TIMEOUT,
        readTimeout: AppConstants.HTTP_TIMEOUT,
      };
      if (body.length > 0) {
        headers['Content-Type'] = 'application/x-www-form-urlencoded';
        options.extraData = body;
      } else {
        headers['Content-Length'] = '0';
      }
      const response: http.HttpResponse = await request.request(url, options);
      const result: ApiResult<string> = this.handleResponse(response);
      if (!result.success) {
        Logger.warn('POST ' + path + ' failed: status=' + result.statusCode + ', error=' + result.error);
      }
      return result;
    } catch (err) {
      Logger.error('POST error (' + path + '): ' + JSON.stringify(err));
      return ApiResult.fail<string>('网络请求失败');
    } finally {
      request.destroy();
    }
  }

  async postMultipart(path: string, formFields: Record<string, string>, filePath: string, fileName: string): Promise<ApiResult<string>> {
    const url: string = this.baseUrl + path;
    Logger.info('POST (multipart) ' + path + ' file=' + fileName);
    const request: http.HttpRequest = http.createHttp();
    try {
      const headers: Record<string, string> = this.buildHeaders();
      const multiFormDataList: http.MultiFormData[] = [
        {
          name: 'torrents',
          contentType: 'application/x-bittorrent',
          filePath: filePath,
          remoteFileName: fileName,
        }
      ];
      const fieldKeys: string[] = Object.keys(formFields);
      for (const key of fieldKeys) {
        multiFormDataList.push({
          name: key,
          contentType: 'text/plain; charset=UTF-8',
          data: formFields[key],
        });
      }
      const response: http.HttpResponse = await request.request(url, {
        method: http.RequestMethod.POST,
        header: headers,
        multiFormDataList: multiFormDataList,
        connectTimeout: AppConstants.HTTP_TIMEOUT,
        readTimeout: 60000,
      });
      return this.handleResponse(response);
    } catch (err) {
      Logger.error('Multipart POST error: ' + JSON.stringify(err));
      return ApiResult.fail<string>('文件上传失败');
    } finally {
      request.destroy();
    }
  }

  async postForLogin(path: string, params: Record<string, string>): Promise<ApiResult<string>> {
    const url: string = this.baseUrl + path;
    Logger.info('POST (login) ' + path);
    const request: http.HttpRequest = http.createHttp();
    try {
      const body: string = this.encodeFormData(params);
      const headers: Record<string, string> = {
        'Content-Type': 'application/x-www-form-urlencoded',
        'Accept': 'text/plain',
        'Cache-Control': 'no-cache',
      };
      if (this.origin.length > 0) {
        headers['Origin'] = this.origin;
        headers['Referer'] = this.origin + '/';
      }
      const response: http.HttpResponse = await request.request(url, {
        method: http.RequestMethod.POST,
        header: headers,
        extraData: body,
        connectTimeout: AppConstants.HTTP_TIMEOUT,
        readTimeout: AppConstants.HTTP_TIMEOUT,
      });

      Logger.info('Login response code: ' + response.responseCode);
      this.logLoginResponseDiagnostics(response);

      const statusCode: number = response.responseCode as number;
      if (statusCode === 204) {
        const hasSid: boolean = this.extractSidFromResponse(response);
        if (!hasSid) {
          Logger.warn('Login returned 204 without SID cookie, continue with session verification');
        }
        return ApiResult.ok<string>('Ok.', statusCode);
      }
      if (statusCode === 200 || statusCode === 201) {
        const resultStr: string = typeof response.result === 'string' ? (response.result as string).trim() : JSON.stringify(response.result);
        Logger.info('Login result: ' + resultStr);
        if (resultStr === 'Ok.') {
          this.extractSidFromResponse(response);
        } else {
          Logger.warn('Login rejected: ' + resultStr + ', SID not extracted');
        }
        return ApiResult.ok<string>(resultStr, statusCode);
      }
      return ApiResult.fail<string>(this.buildHttpErrorMessage('登录失败', response), statusCode);
    } catch (err) {
      Logger.error('Login error: ' + JSON.stringify(err));
      return ApiResult.fail<string>('登录请求失败');
    } finally {
      request.destroy();
    }
  }

  private extractSidFromResponse(response: http.HttpResponse): boolean {
    try {
      const headerRecord: Record<string, Object> = response.header as Record<string, Object>;
      const setCookie: string = this.readHeaderValue(headerRecord, 'Set-Cookie');
      if (this.extractSidFromCookie(setCookie)) {
        return true;
      }

      if (this.extractSidFromCookie(this.readHeaderValue(headerRecord, 'Cookie'))) {
        return true;
      }

      if (this.extractSidFromCookie(response.cookies)) {
        return true;
      }

      const headerStr: string = JSON.stringify(response.header);
      if (this.extractSidFromCookie(headerStr)) {
        return this.sid.length > 0;
      }
      Logger.warn('No SID found in response headers');
    } catch (err) {
      Logger.warn('SID extraction skipped: ' + JSON.stringify(err));
    }
    return false;
  }

  private logLoginResponseDiagnostics(response: http.HttpResponse): void {
    try {
      const headerRecord: Record<string, Object> = response.header as Record<string, Object>;
      const keys: string[] = Object.keys(headerRecord);
      const setCookie: string = this.readHeaderValue(headerRecord, 'Set-Cookie');
      const cookieHeader: string = this.readHeaderValue(headerRecord, 'Cookie');
      const sidInSetCookie: boolean = this.hasSidCookie(setCookie);
      const sidInCookieHeader: boolean = this.hasSidCookie(cookieHeader);
      const sidInResponseCookies: boolean = this.hasSidCookie(response.cookies);
      Logger.info('Login response header keys: ' + keys.join(','));
      Logger.info('Login response SID flags: setCookie=' + sidInSetCookie +
        ', cookieHeader=' + sidInCookieHeader +
        ', responseCookies=' + sidInResponseCookies);
    } catch (err) {
      Logger.warn('Login diagnostics skipped: ' + JSON.stringify(err));
    }
  }

  private buildHeaders(): Record<string, string> {
    const headers: Record<string, string> = {};
    headers['Accept'] = 'application/json';
    if (this.origin.length > 0) {
      headers['Origin'] = this.origin;
      headers['Referer'] = this.origin + '/';
    }
    if (this.apiKey.length > 0) {
      headers['Authorization'] = 'Bearer ' + this.apiKey;
    } else if (this.sid.length > 0) {
      headers['Cookie'] = this.sidCookieName + '=' + this.sid;
    }
    return headers;
  }

  private handleResponse(response: http.HttpResponse): ApiResult<string> {
    const statusCode: number = response.responseCode as number;
    if (statusCode === 200 || statusCode === 201 || statusCode === 204) {
      const result: string = this.responseResultToString(response);
      return ApiResult.ok<string>(result, statusCode);
    }
    if (statusCode === 401 || statusCode === 403) {
      return ApiResult.fail<string>(this.buildHttpErrorMessage('认证失败，请重新登录', response), statusCode);
    }
    return ApiResult.fail<string>(this.buildHttpErrorMessage('请求失败', response), statusCode);
  }

  private buildHttpErrorMessage(prefix: string, response: http.HttpResponse): string {
    const statusCode: number = response.responseCode as number;
    const body: string = this.responseResultToString(response).trim();
    if (body.length > 0) {
      return prefix + ' (' + statusCode + '): ' + body;
    }
    return prefix + ' (' + statusCode + ')';
  }

  private responseResultToString(response: http.HttpResponse): string {
    if (typeof response.result === 'string') {
      return response.result as string;
    }
    if (response.result === undefined || response.result === null) {
      return '';
    }
    return JSON.stringify(response.result);
  }

  private encodeFormData(params: Record<string, string>): string {
    const parts: string[] = [];
    const keys: string[] = Object.keys(params);
    for (const key of keys) {
      const value: string = params[key];
      parts.push(encodeURIComponent(key) + '=' + encodeURIComponent(value));
    }
    return parts.join('&');
  }

  private extractOrigin(url: string): string {
    const schemeEnd: number = url.indexOf('://');
    if (schemeEnd < 0) {
      return url;
    }
    const pathStart: number = url.indexOf('/', schemeEnd + 3);
    if (pathStart < 0) {
      return url;
    }
    return url.substring(0, pathStart);
  }

  private readHeaderValue(headers: Record<string, Object>, name: string): string {
    const keys: string[] = Object.keys(headers);
    const target: string = name.toLowerCase();
    for (const key of keys) {
      if (key.toLowerCase() === target) {
        const value: Object = headers[key];
        if (typeof value === 'string') {
          return value as string;
        }
        if (Array.isArray(value)) {
          return (value as Object[]).join(';');
        }
        return JSON.stringify(value);
      }
    }
    return '';
  }

  private hasSidCookie(cookie: string): boolean {
    return HttpClient.parseSidCookiePair(cookie).length > 0;
  }

  private extractSidFromCookie(cookie: string): boolean {
    const pair: string = HttpClient.parseSidCookiePair(cookie);
    if (pair.length === 0) {
      return false;
    }
    const equalIndex: number = pair.indexOf('=');
    this.sidCookieName = pair.substring(0, equalIndex);
    this.sid = pair.substring(equalIndex + 1);
    Logger.info('Extracted SID cookie: ' + this.sidCookieName + ' (len=' + this.sid.length + ')');
    return true;
  }

  static parseSidCookiePair(cookie: string): string {
    if (!cookie || cookie.length === 0) {
      return '';
    }
    let fallbackPair: string = '';
    let cursor: number = 0;
    const len: number = cookie.length;
    while (cursor < len) {
      while (cursor < len && HttpClient.isTokenBoundary(cookie.charAt(cursor))) {
        cursor++;
      }
      if (cursor >= len) {
        break;
      }
      const nextBoundary: number = HttpClient.findNearestSeparator(cookie, cursor);
      const token: string = cookie.substring(cursor, nextBoundary).trim();
      cursor = nextBoundary + 1;

      const eqIndex: number = token.indexOf('=');
      if (eqIndex <= 0 || eqIndex >= token.length - 1) {
        continue;
      }
      const rawName: string = token.substring(0, eqIndex).trim();
      const rawValue: string = token.substring(eqIndex + 1).trim();
      if (rawName.length === 0 || rawValue.length === 0) {
        continue;
      }
      const lowerName: string = rawName.toLowerCase();
      if (HttpClient.isCookieAttributeName(lowerName)) {
        continue;
      }
      if (lowerName === 'sid') {
        return rawName + '=' + rawValue;
      }
      if (fallbackPair.length === 0 && lowerName.indexOf('sid') >= 0) {
        fallbackPair = rawName + '=' + rawValue;
      }
    }
    return fallbackPair;
  }

  private static findNearestSeparator(cookie: string, start: number): number {
    let minIndex: number = cookie.length;
    const separators: string[] = [';', ',', '"', ']', '\n', '\r'];
    for (const sep of separators) {
      const idx: number = cookie.indexOf(sep, start);
      if (idx >= 0 && idx < minIndex) {
        minIndex = idx;
      }
    }
    return minIndex;
  }

  private static isTokenBoundary(char: string): boolean {
    return char === ';' || char === ',' || char === '"' || char === '[' ||
      char === ']' || char === ' ' || char === '\t' || char === '\n' || char === '\r';
  }

  private static isCookieAttributeName(lowerName: string): boolean {
    return lowerName === 'path' || lowerName === 'domain' || lowerName === 'expires' ||
      lowerName === 'max-age' || lowerName === 'samesite' || lowerName === 'secure' ||
      lowerName === 'httponly' || lowerName === 'priority';
  }
}
