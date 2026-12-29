import '../../data/repository.dart';

const demoClassName = 'قسم تجريبي (أسماء خيالية)';

/// 35 élèves entièrement fictifs, pour essayer l'application.
const demoNames = [
  'آدم التجريبي', 'أحمد النموذجي', 'أروى المثالية', 'إسراء الخيالية', 'أمين التدريبي', 'آية الافتراضية', 'إلياس النموذجي',
  'بلال التجريبي', 'تسنيم المثالية', 'جاسر الخيالي', 'حمزة التدريبي', 'خديجة الافتراضية', 'رامي النموذجي', 'ريم التجريبية',
  'زياد المثالي', 'سارة الخيالية', 'سلمى التدريبية', 'سيف الافتراضي', 'شهد النموذجية', 'صابر التجريبي', 'ضحى المثالية',
  'طه الخيالي', 'عمر التدريبي', 'غادة الافتراضية', 'فرح النموذجية', 'قيس التجريبي', 'لينة المثالية', 'مالك الخيالي',
  'مريم التدريبية', 'ملاك الافتراضية', 'نادر النموذجي', 'نور التجريبية', 'هيثم المثالي', 'ياسمين الخيالية', 'يوسف التدريبي',
];

Future<int> createDemoClass(Repository repo) async {
  final existing = (await repo.classes()).where((c) => c.demo).firstOrNull;
  if (existing != null) return existing.id;
  final id = await repo.addClass(demoClassName, '', demo: true);
  await repo.addStudents(id, demoNames);
  return id;
}
