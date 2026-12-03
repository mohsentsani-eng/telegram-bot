import 'study_momentum.dart';

enum StudyMedal {
  first('اولین قدم', 'یک روز فعالیت ثبت‌شده'),
  threeDays('سه روز مطالعه', 'فعالیت در سه روز متفاوت'),
  streak('سه روز پیوسته', 'فعالیت در سه روز پشت‌سرهم'),
  explorer('کاشف مسیر', 'فعالیت در هفت روز متفاوت');

  const StudyMedal(this.title, this.detail);
  final String title, detail;

  bool earned(StudyMomentum momentum) => switch (this) {
        StudyMedal.first => momentum.activeDays > 0,
        StudyMedal.threeDays => momentum.activeDays >= 3,
        StudyMedal.streak => momentum.bestStreak >= 3,
        StudyMedal.explorer => momentum.activeDays >= 7,
      };

  static StudyMedal? unlocked(StudyMomentum before, StudyMomentum after) {
    for (final medal in values.reversed) {
      if (!medal.earned(before) && medal.earned(after)) return medal;
    }
    return null;
  }
}
