import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_domain/style/style.dart';
import 'package:openlauncher_domain/variables/variable.dart';
import 'package:openlauncher_editor/controls/option_fields.dart';
import 'package:openlauncher_editor/settings/style_settings.dart';
import 'package:openlauncher_testing/host.dart';

void main() {
  testWidgets('a form is made from what a module says can be set', (
    tester,
  ) async {
    var values = <String, Object?>{'text': 'Hello'};
    late StateSetter redraw;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...localHost(),
          configStoreProvider.overrideWithValue(MemoryConfigStore()),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: StatefulBuilder(
                builder: (context, setState) {
                  redraw = setState;
                  return Column(
                    children: optionFields(
                      options: textModule.fields,
                      values: values,
                      onChanged: (next) => setState(() => values = next),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('Hello'), findsOneWidget);
    expect(find.text('Overflow'), findsOneWidget);
    expect(find.text('Scroll speed'), findsNothing);

    redraw(() => values = {...values, 'overflow': 'scroll'});
    await tester.pump();
    expect(find.text('Scroll speed'), findsOneWidget);

    await tester.tap(find.byTooltip('Increase').first);
    await tester.pump();
    expect(values['speed'], 50);
    await tester.tap(find.byTooltip('Decrease').first);
    await tester.pump();
    expect(values.containsKey('speed'), isFalse);
  });

  testWidgets('the form for a look is made from the properties it takes', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(500, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var style = <String, Object?>{'color': '#ff0000'};
    Widget form(List<String> keys) => MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: StatefulBuilder(
            builder: (context, setState) => Column(
              children: styleFields(
                keys: keys,
                style: style,
                onChanged: (key, value) =>
                    setState(() => style = withStyle(style, {key: value})),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpWidget(form(const ['opacity', 'color']));
    expect(find.text('Opacity %'), findsOneWidget);
    expect(find.text('Colour'), findsOneWidget);
    expect(find.text('Background'), findsNothing);
    expect(find.text('Font size'), findsNothing);

    expect(find.text('100'), findsOneWidget);
    await tester.tap(find.byTooltip('Decrease'));
    await tester.pump();
    expect(style, {'color': '#ff0000', 'opacity': 95});
    await tester.tap(find.byTooltip('Increase'));
    await tester.pump();
    expect(style, {'color': '#ff0000'});

    await tester.pumpWidget(form(const [...boxStyle, ...textStyle]));
    for (final prop in stylePropsOf(const [...boxStyle, ...textStyle])) {
      expect(find.text(prop.label), findsOneWidget, reason: prop.key);
    }
    expect(find.text('Individual corners'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(form(scrollbarStyle));
    for (final prop in stylePropsOf(scrollbarStyle)) {
      expect(find.text(prop.label), findsOneWidget, reason: prop.key);
    }
    expect(
      {...boxStyle, ...textStyle, ...scrollbarStyle},
      {for (final prop in styleProps) prop.key},
    );
    expect(tester.takeException(), isNull);
  });

  test('every module says what can be set, each under its own key', () {
    for (final module in moduleTypes) {
      final keys = [for (final option in module.fields) option.key];
      expect(keys.toSet(), hasLength(keys.length), reason: module.name);
    }
    final names = [for (final module in moduleTypes) module.name];
    expect(names.toSet(), hasLength(names.length));
    for (final name in names) {
      expect(moduleNamed(name)?.name, name);
    }
  });

  test('variables go to their form and back as they were', () {
    final variables = {
      'count': const Variable(5),
      'shown': const Variable(
        '{{system:media.title}}',
        access: NodeAccess.public,
      ),
      'icon': const Variable(
        null,
        when: '{{system:weather.sky}}',
        cases: [VarCase(VarTest.equals, 'rain', 'umbrella')],
        otherwise: 'sun',
      ),
    };
    final form = variablesToForm(variables);
    expect(
      variablesToJson(variablesFromForm(form)),
      variablesToJson(variables),
    );
    expect(
      variablesFromForm([
        ...form,
        {'name': 'my var!'},
        {'name': 'count', 'value': '9'},
        {'name': '  '},
      ]).keys,
      ['count', 'shown', 'icon', 'myvar'],
    );
  });

  testWidgets('a list is added to, set and taken from', (tester) async {
    var steps = <Map<String, Object?>>[];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...localHost(),
          configStoreProvider.overrideWithValue(MemoryConfigStore()),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: StatefulBuilder(
                builder: (context, setState) => ListField(
                  option: Field(
                    'press',
                    'Add action',
                    FieldType.list,
                    blank: const {'do': 'set'},
                    fields: (step) =>
                        argFields(const {'var': [], 'value': [], 'of': []}),
                  ),
                  records: steps,
                  onChanged: (next) => setState(() => steps = next),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('None'), findsOneWidget);
    await tester.tap(find.text('Add action'));
    await tester.pump();
    expect(steps, [
      {'do': 'set'},
    ]);
    await tester.enterText(find.widgetWithText(TextField, 'var'), 'open');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.enterText(find.widgetWithText(TextField, 'value'), 'true');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(steps, [
      {'do': 'set', 'var': 'open', 'value': true},
    ]);
    await tester.tap(find.byTooltip('Remove'));
    await tester.pump();
    expect(steps, isEmpty);
  });
}
