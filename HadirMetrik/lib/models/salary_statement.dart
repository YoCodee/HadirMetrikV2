import '../data.dart';

class SalaryComponentItem {
  final int id;
  final String kind;
  final String code;
  final String label;
  final String? explanation;
  final double? quantity;
  final double? rate;
  final double amount;
  final String source;
  final int sortOrder;

  const SalaryComponentItem({
    required this.id,
    required this.kind,
    required this.code,
    required this.label,
    this.explanation,
    this.quantity,
    this.rate,
    required this.amount,
    required this.source,
    required this.sortOrder,
  });

  factory SalaryComponentItem.fromJson(Map<String, dynamic> json) => SalaryComponentItem(
        id: json['id'] as int? ?? 0,
        kind: json['kind'] as String? ?? 'earning',
        code: json['code'] as String? ?? '',
        label: json['label'] as String? ?? '',
        explanation: json['explanation'] as String?,
        quantity: (json['quantity'] as num?)?.toDouble(),
        rate: (json['rate'] as num?)?.toDouble(),
        amount: (json['amount'] as num?)?.toDouble() ?? 0.0,
        source: json['source'] as String? ?? 'compensation',
        sortOrder: json['sort_order'] as int? ?? 0,
      );

  PayLine toPayLine() => PayLine(
        label,
        explanation ?? '',
        amount.toInt(),
      );
}

class SalaryStatementSummary {
  final int id;
  final int payrollPeriodId;
  final String period;
  final String payDate;
  final int employeeId;
  final String employeeName;
  final String employeeNumber;
  final String currency;
  final double totalEarnings;
  final double totalDeductions;
  final double netSalary;
  final String status;
  final List<String> flags;
  final String? reviewedAt;
  final String? publishedAt;

  const SalaryStatementSummary({
    required this.id,
    required this.payrollPeriodId,
    required this.period,
    required this.payDate,
    required this.employeeId,
    required this.employeeName,
    required this.employeeNumber,
    this.currency = 'IDR',
    required this.totalEarnings,
    required this.totalDeductions,
    required this.netSalary,
    required this.status,
    this.flags = const [],
    this.reviewedAt,
    this.publishedAt,
  });

  factory SalaryStatementSummary.fromJson(Map<String, dynamic> json) => SalaryStatementSummary(
        id: json['id'] as int? ?? 0,
        payrollPeriodId: json['payroll_period_id'] as int? ?? 0,
        period: json['period'] as String? ?? '',
        payDate: json['pay_date'] as String? ?? '',
        employeeId: json['employee_id'] as int? ?? 0,
        employeeName: json['employee_name'] as String? ?? '',
        employeeNumber: json['employee_number'] as String? ?? '',
        currency: json['currency'] as String? ?? 'IDR',
        totalEarnings: (json['total_earnings'] as num?)?.toDouble() ?? 0.0,
        totalDeductions: (json['total_deductions'] as num?)?.toDouble() ?? 0.0,
        netSalary: (json['net_salary'] as num?)?.toDouble() ?? 0.0,
        status: json['status'] as String? ?? 'draft',
        flags: (json['flags'] as List?)?.cast<String>() ?? const [],
        reviewedAt: json['reviewed_at'] as String?,
        publishedAt: json['published_at'] as String?,
      );
}

class SalaryStatementDetail {
  final SalaryStatementSummary summary;
  final List<SalaryComponentItem> earnings;
  final List<SalaryComponentItem> deductions;

  const SalaryStatementDetail({
    required this.summary,
    required this.earnings,
    required this.deductions,
  });

  factory SalaryStatementDetail.fromJson(Map<String, dynamic> json) {
    final summary = SalaryStatementSummary.fromJson(json);
    final earnings = (json['earnings'] as List?)
            ?.map((e) => SalaryComponentItem.fromJson(e as Map<String, dynamic>))
            .toList() ??
        const [];
    final deductions = (json['deductions'] as List?)
            ?.map((d) => SalaryComponentItem.fromJson(d as Map<String, dynamic>))
            .toList() ??
        const [];

    return SalaryStatementDetail(
      summary: summary,
      earnings: earnings,
      deductions: deductions,
    );
  }

  Payslip toPayslip() => Payslip(
        summary.period,
        'Dibayar ${summary.payDate}',
        earnings.map((e) => e.toPayLine()).toList(),
        deductions.map((d) => d.toPayLine()).toList(),
        final_: summary.status == 'published',
      );
}
