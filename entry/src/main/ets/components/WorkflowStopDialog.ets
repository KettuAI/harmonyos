// Unified confirmation dialog for stopping a running workflow, matching Kettu's shared stop-flow
// copy and non-destructive primary accent button styling across every screen.

import type { ThemePalette } from '../theme/Palette';
import type { AppLanguage } from '../theme/Strings';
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
