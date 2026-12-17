export type TpToastType = 'info' | 'success' | 'warning' | 'error';

export class TpToast {
  static readonly KEY_MESSAGE: string = 'tpToastMessage';
  static readonly KEY_TYPE: string = 'tpToastType';
  static readonly KEY_TOKEN: string = 'tpToastToken';

  private static hideTimer: number = -1;

  static initStorage(): void {
    AppStorage.setOrCreate(TpToast.KEY_MESSAGE, '');
    AppStorage.setOrCreate(TpToast.KEY_TYPE, 'info');
    AppStorage.setOrCreate(TpToast.KEY_TOKEN, 0);
  }

  static show(message: string, type?: TpToastType, durationMs: number = 2200): void {
    const trimmed: string = message.trim();
    if (trimmed.length === 0) {
      return;
    }
    const resolvedType: TpToastType = type !== undefined ? type : TpToast.inferType(trimmed);
    AppStorage.setOrCreate(TpToast.KEY_TYPE, resolvedType);
    AppStorage.setOrCreate(TpToast.KEY_MESSAGE, trimmed);
    const prev: Object | undefined = AppStorage.get(TpToast.KEY_TOKEN);
    AppStorage.setOrCreate(TpToast.KEY_TOKEN, typeof prev === 'number' ? prev + 1 : 1);

    if (TpToast.hideTimer !== -1) {
      clearTimeout(TpToast.hideTimer);
    }
    TpToast.hideTimer = setTimeout(() => {
      AppStorage.setOrCreate(TpToast.KEY_MESSAGE, '');
      TpToast.hideTimer = -1;
    }, Math.max(1200, durationMs));
  }

  static success(message: string, durationMs: number = 2000): void {
    TpToast.show(message, 'success', durationMs);
  }

  static warning(message: string, durationMs: number = 2400): void {
    TpToast.show(message, 'warning', durationMs);
  }

  static error(message: string, durationMs: number = 2600): void {
    TpToast.show(message, 'error', durationMs);
  }

  static info(message: string, durationMs: number = 2000): void {
    TpToast.show(message, 'info', durationMs);
  }

  static dismiss(): void {
    if (TpToast.hideTimer !== -1) {
      clearTimeout(TpToast.hideTimer);
      TpToast.hideTimer = -1;
    }
    AppStorage.setOrCreate(TpToast.KEY_MESSAGE, '');
  }

  static inferType(message: string): TpToastType {
    if (message.includes('失败') || message.includes('错误') || message.includes('无效') || message.includes('无法')) {
      return 'error';
    }
    if (message.includes('请先') || message.includes('请输入') || message.includes('请填写') ||
      message.includes('请完整') || message.includes('再次点击确认') || message.includes('未找到') ||
      message.includes('未匹配') || message.includes('暂无') || message.includes('无需')) {
      return 'warning';
    }
    if (message.includes('成功') || message.includes('已保存') || message.includes('已开启') ||
      message.includes('已关闭') || message.includes('已恢复') || message.includes('已暂停') ||
      message.includes('已删除') || message.includes('已添加') || message.includes('已移除') ||
      message.includes('已清空') || message.includes('已复制') || message.includes('已设置') ||
      message.includes('已切换') || message.includes('已锁定') || message.includes('已推送') ||
      message.includes('已向') || message.includes('已对') || message.includes('已开始') ||
      message.includes('已替换') || message.includes('已清理') || message.includes('已拉起') ||
      message.includes('已为') || message.includes('已清除') || message.includes('已从') ||
      message.includes('已极速') || message.includes('已按') || message.includes('已继续')) {
      return 'success';
    }
    return 'info';
  }
}
