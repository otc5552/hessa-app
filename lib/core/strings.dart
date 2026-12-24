import 'package:flutter/material.dart';

/// Arabic-first copy. Kept in one place so English can be added without
/// hunting through widgets.
class S {
  static const appName = 'حِصّة';
  static const documentsNote =
      'الصور بتتختار من الجهاز، وفيديو التعريف بيتسجل من الكاميرا أو بيتختار من الجهاز. لو عندك ورقة PDF، صوّرها.';
  static const tagline = 'مجموعات دراسية صغيرة مع معلمين موثوقين';

  static const roleStudent = 'طالب';
  static const roleTeacher = 'معلم';
  static const chooseRole = 'أنت مين؟';
  static const chooseRoleHint = 'اختر نوع الحساب للمتابعة';
  static const iAmStudent = 'أنا طالب';
  static const iAmTeacher = 'أنا معلم';
  static const studentRoleHint = 'أبحث عن مجموعة لمادة معينة';
  static const teacherRoleHint = 'أدرّس وأفتح مجموعات';

  static const signup = 'إنشاء حساب';
  static const login = 'تسجيل الدخول';
  static const logout = 'تسجيل الخروج';
  static const fullName = 'الاسم الكامل';
  static const phone = 'رقم الهاتف';
  static const email = 'البريد الإلكتروني';
  static const password = 'كلمة المرور';
  static const continueLabel = 'متابعة';
  static const save = 'حفظ';
  static const cancel = 'إلغاء';
  static const confirm = 'تأكيد';
  static const retry = 'إعادة المحاولة';
  static const loading = 'جارٍ التحميل…';
  static const empty = 'لا يوجد شيء هنا بعد';
  static const haveAccount = 'عندك حساب؟ سجّل الدخول';
  static const noAccount = 'معندكش حساب؟ أنشئ حساب';
  static const requiredField = 'مطلوب';

  static const stage = 'المرحلة';
  static const grade = 'الصف';
  static const subject = 'المادة';
  static const chooseStage = 'اختر المرحلة';
  static const chooseGrade = 'اختر الصف';
  static const chooseSubject = 'اختر المادة';

  static const teacherSetup = 'بيانات المعلم';
  static const qualification = 'المؤهل الدراسي';
  static const yearsExperience = 'سنوات الخبرة';
  static const walletMethod = 'وسيلة استقبال الأموال';
  static const walletProvider = 'مقدم الخدمة';
  static const walletNumber = 'رقم المحفظة';
  static const walletHolder = 'اسم صاحب الحساب';
  static const walletPendingNote =
      'بيانات المحفظة تظهر للطلاب بعد اعتماد الإدارة فقط.';

  static const browse = 'المجموعات';
  static const teachers = 'المعلمون';
  static const myGroups = 'مجموعاتي';
  static const myBookings = 'حجوزاتي';
  static const createGroup = 'إنشاء مجموعة';
  static const credit = 'الرصيد';
  static const topUp = 'شحن الرصيد';
  static const topUpHistory = 'طلبات الشحن';
  static const groupTitle = 'اسم المجموعة';
  static const description = 'وصف الدرس';
  static const dateTime = 'الموعد';
  static const publish = 'نشر المجموعة';
  static const seats = 'المقاعد';
  static const bookSeat = 'احجز مقعد';
  static const seatConfirmed = 'تم تأكيد المقعد';
  static const cancelBooking = 'إلغاء الحجز';
  static const noRefundNotice =
      'إلغاء الحجز متاح لك في أي وقت، ويُحرَّر المقعد لغيره. إذا كنت قد دفعت للمعلم فالمبلغ بينك وبينه: حِصّة لا تردّ المبلغ ولا تتوسط فيه.';
  static const amount = 'المبلغ (جنيه)';
  static const sendingNumber = 'الرقم اللي حوّلت منه';
  static const transferDate = 'تاريخ التحويل';
  static const receipt = 'صورة الإيصال';
  static const attachReceipt = 'إرفاق صورة التحويل';
  static const submitTopUp = 'إرسال طلب الشحن';
  static const topUpPending =
      'طلبك وصل وبانتظار مراجعة الإدارة. الرصيد بيُضاف بعد الاعتماد فقط.';
  static const pendingReview = 'بانتظار مراجعة الإدارة';
  static const approved = 'معتمد';
  static const rejected = 'مرفوض';
  static const resubmission = 'مطلوب إعادة إرسال';
  static const submitted = 'تم الإرسال';
  static const accountActive = 'الحساب نشط';
  static const accountPending = 'الحساب بانتظار اعتماد الإدارة';
  static const available = 'متاح';
  static const collected = 'مستهلك';
  static const needCredit = 'تحتاج رصيد متاح كفاية لنشر مجموعة. اشحن من صفحة الرصيد.';
  static const noWallet =
      'لازم تضيف وسيلة استقبال أموال وتُعتمد من الإدارة قبل النشر.';
  static const freeSeats = 'مقاعد متاحة';
  static const full = 'مكتملة';
  static const from = 'من';
  static const to = 'إلى';
  static const egp = 'ج.م';
  static const language = 'العربية';
}

class AppColors {
  static const primary = Color(0xFF1F6F5C);
  static const primaryDark = Color(0xFF14503F);
  static const accent = Color(0xFFF2B705);
  static const bg = Color(0xFFF6F7F4);
  static const surface = Colors.white;
  static const ink = Color(0xFF14231F);
  static const muted = Color(0xFF5A6A63);
  static const line = Color(0xFFE2E6E1);
  static const success = Color(0xFF2E7D32);
  static const warn = Color(0xFFB26A00);
  static const danger = Color(0xFFB3261E);
}

ThemeData hessaTheme() {
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.primary,
      primary: AppColors.primary,
      secondary: AppColors.accent,
      surface: AppColors.surface,
    ),
    scaffoldBackgroundColor: AppColors.bg,
    fontFamilyFallback: const ['Cairo', 'Noto Naskh Arabic', 'Roboto'],
  );
  return base.copyWith(
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.bg,
      foregroundColor: AppColors.ink,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: AppColors.ink,
      ),
    ),
    cardTheme: CardThemeData(
      color: AppColors.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.line),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.primary, width: 1.6),
      ),
      labelStyle: const TextStyle(color: AppColors.muted),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: AppColors.primary),
    ),
    chipTheme: base.chipTheme.copyWith(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ),
    dividerTheme: const DividerThemeData(color: AppColors.line, thickness: 1),
  );
}
