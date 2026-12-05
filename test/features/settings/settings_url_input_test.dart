import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oriontv_flutter/features/settings/settings_sections.dart';

/// 特征测试：锁定设置页地址输入框的 TV 端行为。
///
/// 电视的软键盘是一个独立窗口：输入框一获得焦点就会弹出键盘，
/// 键盘随即抢走方向键，遥控器既看不到「保存设置」也走不出输入框。
/// TV 端因此改成「只读展示 + 选中后弹窗编辑」。
void main() {
  late TextEditingController controller;
  late FocusNode focusNode;

  setUp(() {
    controller = TextEditingController(text: 'http://192.168.1.10:3000');
    focusNode = FocusNode();
  });

  tearDown(() {
    controller.dispose();
    focusNode.dispose();
  });

  Future<void> pumpInput(
    WidgetTester tester, {
    required bool tvMode,
    ValueChanged<String>? onChanged,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SettingsUrlInput(
            controller: controller,
            focusNode: focusNode,
            placeholder: '输入服务器地址',
            tvMode: tvMode,
            onChanged: onChanged ?? (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('TV 端展示为只读值行，不创建文本输入框', (tester) async {
    await pumpInput(tester, tvMode: true);

    // 没有 TextField → 不建立文本输入连接，系统不会弹软键盘，
    // 方向键也不会被键盘窗口抢走。
    expect(find.byType(TextField), findsNothing);
    // 当前值仍然可见。
    expect(find.text('http://192.168.1.10:3000'), findsOneWidget);
  });

  testWidgets('TV 端按遥控器确定键弹出编辑框，确定后回调新值', (tester) async {
    String? changed;
    await pumpInput(
      tester,
      tvMode: true,
      onChanged: (value) => changed = value,
    );

    focusNode.requestFocus();
    await tester.pumpAndSettle();

    // 电视遥控器中心键是 select，键盘回车是 enter，两者都应触发编辑。
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();

    // 编辑弹窗已打开，里面才是真正可输入的 TextField。
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('确定'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'http://10.0.2.2:3000');
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();

    expect(changed, 'http://10.0.2.2:3000');
    expect(controller.text, 'http://10.0.2.2:3000');
  });

  testWidgets('TV 端按回车键同样弹出编辑框，取消后保留原值', (tester) async {
    String? changed;
    await pumpInput(
      tester,
      tvMode: true,
      onChanged: (value) => changed = value,
    );

    focusNode.requestFocus();
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'http://10.0.2.2:3000');
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    expect(changed, isNull);
    expect(controller.text, 'http://192.168.1.10:3000');
  });

  testWidgets('非 TV 端仍是可编辑的文本输入框', (tester) async {
    await pumpInput(tester, tvMode: false);

    expect(find.byType(TextField), findsOneWidget);
  });
}
