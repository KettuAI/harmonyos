import { bundleManager, common } from '@kit.AbilityKit';
import { UIContext } from '@kit.ArkUI';
import { deviceInfo } from '@kit.BasicServicesKit';
import { i18n } from '@kit.LocalizationKit';
import { http } from '@kit.NetworkKit';
import {
  ACCOUNT_ORIGIN, AccountCrypto, AccountError, AccountResponse, AccountService, AccountSession,
  AccountTransport, AccountViewState, ClientInfo, currentCryptoPrimitives,
  encodeBase64Url, utf8Encode,
} from '@kettu/kit';
import { SecureAccountVault } from './AccountVault';
import { loadAppearancePrefs } from './AppearancePrefs';

export const ACCOUNT_STATE_KEY: string = 'kettu_account_state';

class HarmonyAccountTransport implements AccountTransport {
  async request(path: string, method: string, headers: Record<string, string>, body: string): Promise<AccountResponse> {
    const request = http.createHttp();
    const options: http.HttpRequestOptions = {
      method: method === 'POST' ? http.RequestMethod.POST :
        method === 'DELETE' ? http.RequestMethod.DELETE : http.RequestMethod.GET,
      header: headers,
      expectDataType: http.HttpDataType.STRING,
      usingCache: false,
      maxRedirects: 0,
      maxLimit: 64 * 1024,
      connectTimeout: 15000,
      readTimeout: 15000,
    };
    // HarmonyOS @kit.NetworkKit rejects extraData: "" with error 401 ("parameter error");
    // omit extraData on empty-body POSTs such as /api/v1/relay/token.
    if (method === 'POST' && body.length > 0) {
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
export const accountTransport: AccountTransport = new HarmonyAccountTransport();
export const accountSession: AccountSession = new AccountSession(
  new AccountService(accountTransport), accountVault, new HarmonyAccountCrypto(),
  (state: AccountViewState): void => {
    AppStorage.setOrCreate<AccountViewState>(ACCOUNT_STATE_KEY, state);
  },
);

export function initializeAccount(filesDir: string): void {
  accountVault.initialize(filesDir);
  accountSession.setLanguage(accountLanguage());
  accountSession.initialize();
}

function accountLanguage(): string {
  const preference = loadAppearancePrefs().language;
  const language = preference === 'system' ? i18n.System.getSystemLanguage() : preference;
  return language.toLowerCase().startsWith('zh') ? 'zh-CN' : 'en';
}

export async function refreshAccount(language: string = accountLanguage()): Promise<void> {
  accountSession.setLanguage(language);
  await accountSession.check();
}

export async function signInAccount(context: common.Context | undefined, language: string, name?: string | null): Promise<void> {
  accountSession.setLanguage(language);
  const client: ClientInfo = {
    kind: 'harmonyos', name: name || deviceInfo.marketName || deviceInfo.productModel,
    os: `HarmonyOS ${deviceInfo.osFullName}`, arch: deviceInfo.abiList,
    version: bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT).versionName,
  };
  await accountSession.signIn(client, async (url: string): Promise<void> => {
    if (context === undefined) {
      throw new AccountError('browser');
    }
    await (context as common.UIAbilityContext).openLink(url);
  });
}

export async function confirmAccountSignOut(context: UIContext, zh: boolean): Promise<void> {
  await accountSession.confirmSignOut(async (): Promise<boolean> => {
    const result = await context.getPromptAction().showDialog({
      title: zh ? '退出 Kettu 登录？' : 'Sign out of Kettu?',
      message: zh ? '通过中继连接的电脑会保留，重新登录后可再次连接。' :
        'Computers reached through the relay stay on this device and connect again once you sign in.',
      buttons: [
        { text: zh ? '取消' : 'Cancel', color: '' },
        { text: zh ? '退出登录' : 'Sign out', color: '#D92D20' },
      ],
    });
    return result.index === 1;
  });
}

export async function openAccountDevices(context: common.Context | undefined, zh: boolean): Promise<void> {
  if (context === undefined) {
    throw new AccountError('browser');
  }
  await (context as common.UIAbilityContext).openLink(`${ACCOUNT_ORIGIN}${zh ? '/zh-CN' : ''}/account/devices/`);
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
      return zh ? '此账号已停用，请联系 hello@kettu.sh。' : 'This account has been disabled. Contact hello@kettu.sh.';
    case 'expired':
    case 'invalid_token':
      return zh ? '登录已失效，请重新登录。' : 'Your sign-in has ended. Please sign in again.';
    case 'invalid_grant':
      if (state.reason === 'signed_out_from_account_page') {
        return zh ? '此设备已在 Kettu 网站上退出登录。' : 'This device was signed out on the Kettu website.';
      }
      if (state.reason === 'signed_out_by_admin') {
        return zh ? 'Kettu 支持团队已结束此设备的登录。' : 'The Kettu support team ended the sign-in on this device.';
      }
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
