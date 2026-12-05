# THE LAST TRAIN — دليل التشغيل والبناء والتحقق (v1.3.1 Unified)

## 1. المتطلبات
- **Godot 4.3** (`GL Compatibility`).
- **للعب الجماعي:** منفذ **UDP 2456** (بروتوكول ENet يعمل على UDP وليس TCP).

## 2. البناء والاختبار التلقائي عبر GitHub Actions
1. فك الضغط عن `THE_LAST_TRAIN_READY_GITHUB_v1.3.1.zip` وادخل داخل مجلد `THE_LAST_TRAIN`.
2. ارفع محتويات المجلد مباشرة إلى جذر مستودع GitHub (بحيث يكون `project.godot` و`.github/workflows/build.yml` في الجذر).
3. في تبويب **Actions** سيقوم GitHub بالترتيب بـ:
   - تشغيل فاحص البنية `python3 tests/validate_project.py`
   - استيراد المشروع في Godot 4.3 وفحص GDScript
   - تشغيل اختبارات Godot الفعلية `tests/run_godot_tests.gd` (فتح المشاهد الـ 10، الخامات، الأصوات، قفل الذكريات، الحفظ، النهايات، وصلاحيات RPC)
   - تصدير **APK** و**AAB (Gradle)** و**Windows EXE** ورفع سجلات البناء والاختبار (`THE_LAST_TRAIN-Build-Logs`)

## 3. تشغيل الاختبارات محليًا عند توفر Godot 4.3
```bash
python3 tests/validate_project.py
godot --headless --path . --import
godot --headless --path . --script res://tests/run_godot_tests.gd
```

## 4. التحكم
- `W A S D` / الأسهم: الحركة | الفأرة أو السحب يمينًا: الكاميرا | `Shift` / `RUN`: الركض | `E` / `Enter` / `INTERACT`: التفاعل | `Esc` / `MENU`: القائمة.
- **ملاحظة:** الذكريات التابعة لفصول قادمة تظهر بلون مختوم/مقفول تلقائيًا وتُفتح وتضيء بمجرد إنهاء الفصل الحالي.
