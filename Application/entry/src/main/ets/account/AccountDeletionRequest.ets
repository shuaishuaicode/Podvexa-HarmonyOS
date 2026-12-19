// SPDX-License-Identifier: GPL-3.0-or-later
import { AuthUser } from './AuthCodec';

export const ACCOUNT_DELETION_EMAIL: string = '1140965679@qq.com';
export const ACCOUNT_DELETION_SUBJECT: string = 'Podvexa 账号注销申请';

export function accountDeletionBody(user?: AuthUser): string {
  if (!user) return '请协助注销我名下的 Podvexa 账号并删除关联个人信息。\n\n（请在邮件中补充账号 ID 或绑定手机号）\n';
  return `账号 ID：${user.id}\n账号：${user.username || '未提供'}\n绑定手机号：${user.mobile || '未提供'}\n昵称：${user.nickname || '未提供'}\n\n` +
    '我申请注销上述 Podvexa 账号并删除关联个人信息，请按隐私政策公布的处理时限办理。\n';
}

export function accountDeletionMailUri(user?: AuthUser): string {
  return 'mailto:' + ACCOUNT_DELETION_EMAIL + '?subject=' + encodeURIComponent(ACCOUNT_DELETION_SUBJECT) +
    '&body=' + encodeURIComponent(accountDeletionBody(user));
}

export function deletionCopyText(user?: AuthUser): string {
  return '收件邮箱：' + ACCOUNT_DELETION_EMAIL + '\n主题：' + ACCOUNT_DELETION_SUBJECT + '\n\n' + accountDeletionBody(user);
}
