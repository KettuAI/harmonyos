import { common } from '@kit.AbilityKit';
import { deviceInfo } from '@kit.BasicServicesKit';
import { http } from '@kit.NetworkKit';
import { currentCryptoPrimitives, encodeBase64Url, utf8Encode } from '@kettu/kit';
import { ACCOUNT_ORIGIN, AccountClient, AccountError, AccountResponse, AccountService, AccountTransport } from './AccountService';
import { AccountCrypto, AccountSession, AccountViewState } from './AccountSession';
import { SecureAccountVault } from './AccountVault';

export const ACCOUNT_STATE_KEY: string = 'kettu_account_state';

class HarmonyAccountTransport implements AccountTransport {
  async request(path: string, method: string, headers: Record<string, string>, body: string): Promise<AccountResponse> {
    const request = http.createHttp();
    const options: http.HttpRequestOptions = {
      method: method === 'POST' ? http.RequestMethod.POST : http.RequestMethod.GET,
      header: headers,
      expectDataType: http.HttpDataType.STRING,
      usingCache: false,
      maxRedirects: 0,
      maxLimit: 64 * 1024,
      connectTimeout: 15000,
      readTimeout: 15000,
    };
    if (method === 'POST') {
      options.extraData = body;
    }
    try {
      const response = await request.request(ACCOUNT_ORIGIN + path, options);
      return { status: response.responseCode, body: response.result as string };
    } finally {
      request.destroy();
    }
  }
}

class HarmonyAccountCrypto implements AccountCrypto {
  randomToken(bytes: number): string {
    return encodeBase64Url(currentCryptoPrimitives().randomBytes(bytes));
  }

  async challenge(verifier: string): Promise<string> {
    return encodeBase64Url(await currentCryptoPrimitives().sha256(utf8Encode(verifier)));
  }
}

// AppStorage contains the public view state only. Credentials stay inside AccountSession and Asset Store.
const accountVault: SecureAccountVault = new SecureAccountVault();
export const accountSession: AccountSession = new AccountSession(
  new AccountService(new HarmonyAccountTransport()), accountVault, new HarmonyAccountCrypto(),
  (state: AccountViewState): void => {
    AppStorage.setOrCreate<AccountViewState>(ACCOUNT_STATE_KEY, state);
  },
);

export function initializeAccount(filesDir: string): void {
  accountVault.initialize(filesDir);
  accountSession.initialize();
}

export async function signInAccount(context: common.Context | undefined, language: string, name?: string | null): Promise<void> {
  accountSession.setLanguage(language);
  const client: AccountClient = {
    kind: 'harmonyos', name: name || deviceInfo.marketName || deviceInfo.productModel,
    os: `HarmonyOS ${deviceInfo.osFullName}`, arch: deviceInfo.abiList, version: '0.0.1',
  };
  await accountSession.signIn(client, async (url: string): Promise<void> => {
    if (context === undefined) {
      throw new AccountError('browser');
    }
    await (context as common.UIAbilityContext).openLink(url);
  });
}

export function accountMessage(state: AccountViewState, zh: boolean): string {
  switch (state.error) {
    case 'storage':
      return zh ? '无法安全保存登录信息。请重试或清除本机登录信息。' : 'Could not save sign-in securely. Retry or clear saved sign-in.';
    case 'network':
      return zh ? '无法连接账号服务，请检查网络后重试。' : 'Could not reach the account service. Check your connection and retry.';
    case 'browser':
      return zh ? '无法打开登录网页，请重试。' : 'Could not open the sign-in page. Please retry.';
    case 'device_limit':
      return zh ? '已达到设备数量上限，请在 kettu.sh 账号页面移除旧设备。' : 'Device limit reached. Remove an old device on your kettu.sh account page.';
    case 'account_disabled':
      return zh ? '此账号已停用。' : 'This account has been disabled.';
    case 'expired':
    case 'invalid_grant':
    case 'invalid_token':
      return zh ? '登录已失效，请重新登录。' : 'Your sign-in has ended. Please sign in again.';
    case 'revocation':
      return zh ? '本机已退出。服务端撤销失败，可在 kettu.sh 设备页面移除此设备。' : 'Signed out locally. Remote revocation failed. Remove this device on kettu.sh.';
    case 'service':
      return zh ? '账号服务未能完成请求，请重试。' : 'The account service could not complete the request. Please retry.';
  }
  if (state.status === 'signingIn') {
    return zh ? '请在浏览器中完成登录，或取消。' : 'Finish signing in in your browser, or cancel.';
  }
  if (state.busy) {
    return zh ? '正在更新账号…' : 'Updating account…';
  }
  return '';
}
