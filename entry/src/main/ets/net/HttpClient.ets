import { http } from '@kit.NetworkKit';

/**
 * HTTP 响应封装。
 */
export class HttpResult {
  ok: boolean = false;
  status: number = 0;
  body: string = '';
  header: Record<string, string> = {};
}

/**
 * HTTP 客户端 —— 替换源项目 WebNet 封装，基于 @kit.NetworkKit 的 http 模块。
 * 需在 module.json5 声明 ohos.permission.INTERNET（已配置）。
 */
export class HttpClient {
  static async request(url: string, method: http.RequestMethod, body: string,
    header: Record<string, string>, maxRedirects: number = 30,
    skipValidation: boolean = false): Promise<HttpResult> {
    const req: http.HttpRequest = http.createHttp();
    const result: HttpResult = new HttpResult();
    try {
      const options: http.HttpRequestOptions = {
        method: method,
        header: header,
        extraData: body,
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: 15000,
        readTimeout: 20000,
        maxRedirects: maxRedirects,
        remoteValidation: (skipValidation ? 'skip' : 'system') as http.RemoteValidation
      };
      const resp: http.HttpResponse = await req.request(url, options);
      result.status = resp.responseCode as number;
      result.ok = result.status === 200;
      result.body = resp.result as string;
      const hobj: Object = resp.header;
      if (hobj !== undefined && hobj !== null) {
        result.header = hobj as Record<string, string>;
      }
    } catch (e) {
      result.ok = false;
      result.status = -1;
      result.body = '';
    } finally {
      req.destroy();
    }
    return result;
  }

  static get(url: string, header: Record<string, string>): Promise<HttpResult> {
    return HttpClient.request(url, http.RequestMethod.GET, '', header);
  }

  static post(url: string, body: string, header: Record<string, string>): Promise<HttpResult> {
    return HttpClient.request(url, http.RequestMethod.POST, body, header);
  }

  /** 不跟随重定向（maxRedirects=0），用于读取 302 的 Location */
  static getNoRedirect(url: string, header: Record<string, string>): Promise<HttpResult> {
    return HttpClient.request(url, http.RequestMethod.GET, '', header, 0);
  }

  /** 跳过证书校验的 GET（用于证书链异常的站点，如 mobilecdn.kugou.com） */
  static getInsecure(url: string, header: Record<string, string>): Promise<HttpResult> {
    return HttpClient.request(url, http.RequestMethod.GET, '', header, 30, true);
  }
}