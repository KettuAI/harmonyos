// Shared localized wording for connection, host, and protocol errors.
// Maps raw error tokens (offline, host_restarted, timeout, etc.) to clear sentences
// in the app's language that explain what happened and whether trying again helps.

interface CodedError {
  code?: string;
  message?: string;
}

function isZh(language: string): boolean {
  return language === 'zh-CN' || language.startsWith('zh');
}

function normalizeToken(raw: string): string {
  return raw.trim().toLowerCase().replace(/[\s-]+/g, '_');
}

function extractCodeAndMessage(error: unknown): [string, string] {
  if (typeof error === 'string') {
    const trimmed = error.trim();
    return ['', trimmed];
  }
  if (error !== null && typeof error === 'object') {
    const coded = error as CodedError;
    const code = typeof coded.code === 'string' ? coded.code.trim() : '';
    const message = typeof coded.message === 'string' ? coded.message.trim() : '';
    return [code, message];
  }
  return ['', ''];
}

function sentenceForToken(token: string, zh: boolean): string | null {
  switch (token) {
    case 'offline':
    case 'host_is_offline':
    case 'host_offline':
    case 'computer_is_offline':
    case 'not_connected':
    case 'unreachable':
    case 'host_unreachable':
      return zh
        ? '这台电脑未连接，请等它重新上线后再试。'
        : 'This computer is not connected. Try again once it is back online.';

    case 'host_restarted':
    case 'connection_reset':
    case 'connection_closed':
    case 'connection_lost':
    case 'disconnected':
    case 'closed':
      return zh
        ? '等待回应时与这台电脑的连接中断了，请重试。'
        : 'The connection to this computer broke while waiting for an answer. Try again.';

    case 'timeout':
    case 'timed_out':
    case 'request_timed_out':
    case 'request_timeout':
    case 'gateway_timeout':
    case 'deadline_exceeded':
      return zh
        ? '这台电脑长时间没有回应，请重试。'
        : 'This computer took too long to answer. Try again.';

    case 'unavailable':
    case 'host_unavailable':
    case 'service_unavailable':
    case 'temporarily_unavailable':
      return zh
        ? '这台电脑暂时无法处理这个请求，请稍后再试。'
        : 'This computer is temporarily unavailable. Try again in a moment.';

    case 'invalid_message':
    case 'malformed_response':
    case 'bad_response':
      return zh
        ? '这台电脑返回的内容无法读取，请重试。'
        : 'The answer from this computer could not be read. Try again.';

    case 'unknown_method':
    case 'method_not_found':
    case 'unsupported':
    case 'not_supported':
    case 'not_implemented':
      return zh
        ? '这台电脑上的 Kettu 版本过旧，不支持此操作；请先更新电脑端，重试无效。'
        : 'This computer needs a newer version of Kettu for this action. Trying again will not help until it updates.';

    case 'unauthorized':
    case 'unauthenticated':
    case 'forbidden':
    case 'permission_denied':
    case 'access_denied':
      return zh
        ? '这台电脑拒绝了这项操作；调整权限前重试无效。'
        : 'This computer did not allow that action. Trying again will not help unless permissions change.';

    case 'cancelled':
    case 'canceled':
    case 'aborted':
      return zh
        ? '操作在完成前已取消，如需继续请重试。'
        : 'The request was cancelled before it finished. Try again if you still need it.';

    case 'network_error':
    case 'network_failed':
    case 'fetch_failed':
      return zh
        ? '网络连接出现问题，请检查网络后重试。'
        : 'A network problem interrupted the request. Check your connection and try again.';

    default:
      return null;
  }
}

/**
 * Turns a caught error or raw error string into a clear localized sentence.
 * Raw link/host tokens (offline, Host is offline, host_restarted, timeout, etc.) are
 * translated into the app's language with what happened and whether retrying helps.
 * Human-readable messages from the host pass through untouched.
 */
export function friendlyErrorWords(error: unknown, language: string, fallback: string = ''): string {
  const zh = isZh(language);
  const extracted = extractCodeAndMessage(error);
  const code = extracted[0];
  const message = extracted[1];

  if (message.length > 0) {
    const byMsg = sentenceForToken(normalizeToken(message), zh);
    if (byMsg !== null) return byMsg;
    // Strip trailing punctuation/details on known raw tokens like "timeout: 15000ms" or "host_restarted".
    const prefix = message.split(':')[0]?.trim() ?? '';
    if (prefix.length > 0 && prefix !== message) {
      const byPrefix = sentenceForToken(normalizeToken(prefix), zh);
      if (byPrefix !== null) return byPrefix;
    }
  }

  if (code.length > 0) {
    const byCode = sentenceForToken(normalizeToken(code), zh);
    if (byCode !== null) return byCode;
  }

  if (message.length > 0) return message;
  if (fallback.length > 0) return fallback;
  return zh ? '操作未能完成，请重试。' : 'Something went wrong. Try again.';
}
