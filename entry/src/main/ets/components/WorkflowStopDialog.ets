// Unified confirmation dialogs for stopping a running workflow and for bringing a step back that
// stops others, matching Kettu's shared copy and non-destructive primary accent button styling
// across every screen.

import type { ThemePalette } from '../theme/Palette';
import type { AppLanguage } from '../theme/Strings';
import { joinQuotedSteps, withStep, workflowRunCopy } from '../theme/WorkflowRunStrings';
import { workflowCopy } from '../theme/WorkflowStrings';
import type { WorkflowStopPrompt } from '../theme/WorkflowStrings';

export function showStopWorkflowConfirm(
  uiContext: UIContext,
  prompt: WorkflowStopPrompt,
  palette: ThemePalette,
  lang: AppLanguage,
  onConfirm: () => void,
): void {
  const copy = workflowCopy(lang);
  uiContext.showAlertDialog({
    title: prompt.title,
    message: prompt.message,
    autoCancel: true,
    alignment: DialogAlignment.Center,
    primaryButton: {
      value: copy.stopWorkflowKeepRunning,
      fontColor: palette.ink,
      backgroundColor: palette.subtle,
      action: (): void => {},
    },
    secondaryButton: {
      value: copy.cancelTask,
      defaultFocus: true,
      fontColor: palette.primaryInk,
      backgroundColor: palette.primaryBg,
      action: (): void => onConfirm(),
    },
  });
}

/** Asks before a step left out comes back while steps after it, `stopped` by name, are at work. */
export function showBringBackConfirm(
  uiContext: UIContext,
  step: string,
  stopped: string[],
  palette: ThemePalette,
  lang: AppLanguage,
  onConfirm: () => void,
): void {
  const copy = workflowRunCopy(lang);
  const stops = (stopped.length === 1 ? copy.bringBackOne : copy.bringBackMany).split('{target}').join(step);
  uiContext.showAlertDialog({
    title: withStep(copy.bringBackTitle, step),
    message: `${withStep(stops, joinQuotedSteps(stopped, lang))}${lang === 'zh-CN' ? '' : ' '}${copy.bringBackKept}`,
    autoCancel: true,
    alignment: DialogAlignment.Center,
    primaryButton: {
      value: workflowCopy(lang).cancel,
      fontColor: palette.ink,
      backgroundColor: palette.subtle,
      action: (): void => {},
    },
    secondaryButton: {
      value: copy.bringBack,
      defaultFocus: true,
      fontColor: palette.primaryInk,
      backgroundColor: palette.primaryBg,
      action: (): void => onConfirm(),
    },
  });
}
