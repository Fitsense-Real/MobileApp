// QA Android (docs/integracion_final_estudio/qa_android): the PC script that starts the TEST backend must work with the
// definitive backend and must never point anywhere but a local, throwaway database.
//
// Since Backend #105 the backend does not migrate a database unless `fitsense.flyway.migrate=true`: on the new, empty
// `kora_qa_android` it stops with FLYWAY_PROTEGIDO (69 pending migrations) and step 1 of the QA never starts. Since #104
// its default database is the project's real one (Neon): the script must keep naming the local one explicitly.
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final script = File('docs/integracion_final_estudio/qa_android/1_backend_de_pruebas.ps1').readAsStringSync();
  final args = RegExp(r'"(--[^"]+)"').allMatches(script).map((m) => m[1]!).toList();
  String? value(String name) => args.where((a) => a.startsWith('--$name=')).map((a) => a.substring(name.length + 3)).firstOrNull;

  test('the test backend migrates its own new local database (Backend #105)', () {
    expect(value('fitsense.flyway.migrate'), 'true', reason: 'without it the backend refuses to start on the new kora_qa_android');
  });

  test('only the local throwaway database: never the default (Neon) one', () {
    expect(value('spring.datasource.url'), 'jdbc:postgresql://localhost:5432/kora_qa_android');
    expect(value('spring.flyway.url'), 'jdbc:postgresql://localhost:5432/kora_qa_android');
    expect(value('spring.datasource.username'), isNotNull, reason: 'since #104 the default user is the Neon one');
    expect(script.toLowerCase(), isNot(contains('neon.tech')));
  });

  test('nothing real is reached: AI, push and the weekly-cycle trigger off; recovery codes only in the console', () {
    expect(value('fitsense.ai.enabled'), 'false');
    expect(value('fitsense.push.enabled'), 'false');
    expect(value('fitsense.cycle.manual-run.enabled'), 'false');
    expect(value('fitsense.password-reset.delivery'), 'dev-log');
    expect(script, contains('Remove-Item Env:REPLICATE_API_TOKEN'));
  });
}
