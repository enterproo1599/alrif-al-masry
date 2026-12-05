/// Arabic labels for the server WIR lifecycle and overall decision status.
///
/// The database stores the canonical English codes from `docs/spec/09`; the UI
/// never displays those codes directly.
library;

String wirStatusLabel(String status) {
  return switch (status) {
    'DRAFT' => 'مسودة',
    'SUBMITTED' => 'مُقدَّم',
    'SURVEY_REVIEW' => 'مراجعة المساحة',
    'CONSULTANT_REVIEW' => 'مراجعة الاستشاري',
    'DECIDED' => 'تم القرار',
    'WITHDRAWN' => 'مسحوب',
    _ => status,
  };
}

String wirOverallStatusLabel(String status) {
  return switch (status) {
    'APPROVED' => 'معتمد',
    'PARTIALLY_APPROVED' => 'معتمد جزئيًا',
    'NOT_APPROVED' => 'غير معتمد',
    'PENDING' => 'قيد الانتظار',
    _ => status,
  };
}
