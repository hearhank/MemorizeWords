import { common, Want } from '@kit.AbilityKit';
import { pasteboard } from '@kit.BasicServicesKit';

// 举报受理邮箱：用户点击「打开邮件并举报」时预填为收件人
export const REPORT_EMAIL: string = 'hankchen@petalmain.com';
// 邮件主题前缀：便于在收件箱里区分举报来信
const REPORT_SUBJECT_PREFIX: string = 'Memorize 举报与投诉';

export interface ReportContent {
  subject: string;
  body: string;
  // 纯文本：复制到剪贴板用，比邮件正文多带一行受理邮箱
  plain: string;
}

// 把用户选择的举报类型与情况说明拼成邮件主题、正文与复制用纯文本。
// 纯函数，不碰任何系统能力，方便视图层直接调用。
export function buildReportContent(typeLabel: string, detail: string): ReportContent {
  const safeDetail = detail.trim().length > 0 ? detail.trim() : '（未填写）';
  const subject = `${REPORT_SUBJECT_PREFIX} - ${typeLabel}`;
  const body = `举报类型：${typeLabel}\n情况说明：\n${safeDetail}`;
  const plain = `${subject}\n\n${body}\n\n受理邮箱：${REPORT_EMAIL}`;
  return { subject: subject, body: body, plain: plain };
}

// 复制举报内容到系统剪贴板；失败返回 false，由调用方提示
export async function copyReportText(text: string): Promise<boolean> {
  try {
    const board = pasteboard.getSystemPasteboard();
    const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
    await board.setData(data);
    return true;
  } catch (error) {
    return false;
  }
}

// 用 mailto 拉起系统邮件应用并预填收件人 / 主题 / 正文。
// 官方文档固定写法：action = 'ohos.want.action.sendToData'，uri 为 mailto 协议串。
// 设备没有邮件应用时 startAbility 会抛错，返回 false，调用方退化为「复制内容」。
export async function openReportMail(context: common.UIAbilityContext, to: string,
  subject: string, body: string): Promise<boolean> {
  try {
    const uri = `mailto:${encodeURIComponent(to)}?subject=${encodeURIComponent(subject)}&body=${encodeURIComponent(body)}`;
    const want: Want = {
      action: 'ohos.want.action.sendToData',
      uri: uri
    };
    await context.startAbility(want);
    return true;
  } catch (error) {
    return false;
  }
}
