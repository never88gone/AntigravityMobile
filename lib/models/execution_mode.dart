enum ExecutionMode {
  defaultMode('', '标准确认', '工具执行与敏感文件修改会请求确认'),
  acceptEdits('accept-edits', '自动编辑', '自动批准工作区文件编辑，命令仍会确认'),
  auto('auto', '自动模式', '自动判断并沙盒执行可逆操作（个人账号可用）'),
  plan('plan', '规划模式', '先调研并制定计划，不直接修改代码');

  const ExecutionMode(this.cliValue, this.label, this.description);
  final String cliValue;
  final String label;
  final String description;

  static ExecutionMode fromCliValue(String? val) {
    for (final m in values) {
      if (m.cliValue == (val ?? '')) return m;
    }
    return ExecutionMode.defaultMode;
  }
}
