import 'package:material_ui/material_ui.dart';

enum EntryType {
  asset('Asset'),
  liability('Liability');

  const EntryType(this.label);

  final String label;
}

/// Groups used for the holdings list and the allocation donut. Asset groups are
/// the ones that appear in the allocation chart; loan groups keep the liability
/// tab tidy.
enum CategoryGroup {
  cashAndBank('Cash and bank', Color(0xFF2F6FED)),
  fixedIncome('Fixed income', Color(0xFF5B6CC4)),
  marketLinked('Market linked', Color(0xFF0E8F6E)),
  preciousMetals('Precious metals', Color(0xFFC08A2E)),
  crypto('Crypto', Color(0xFFE08A2E)),
  realAssets('Real assets', Color(0xFF7A5C3E)),
  other('Other', Color(0xFF6B7280)),
  loans('Loans', Color(0xFFB4534B)),
  creditCards('Credit cards', Color(0xFFC25E4A));

  const CategoryGroup(this.label, this.color);

  final String label;
  final Color color;

  bool get isAssetGroup =>
      this != CategoryGroup.loans && this != CategoryGroup.creditCards;

  /// Friendly label used in Insights and targets.
  String get shortLabel {
    return switch (this) {
      CategoryGroup.cashAndBank => 'Cash',
      CategoryGroup.fixedIncome => 'Debt',
      CategoryGroup.marketLinked => 'Equity',
      CategoryGroup.preciousMetals => 'Gold',
      CategoryGroup.crypto => 'Crypto',
      CategoryGroup.realAssets => 'Real assets',
      CategoryGroup.other => 'Other',
      CategoryGroup.loans => 'Loans',
      CategoryGroup.creditCards => 'Credit cards',
    };
  }
}

enum Category {
  savingsAccount(
    'Savings account',
    EntryType.asset,
    CategoryGroup.cashAndBank,
    Icons.account_balance_outlined,
    Color(0xFF2F6FED),
  ),
  cashInHand(
    'Cash in hand',
    EntryType.asset,
    CategoryGroup.cashAndBank,
    Icons.payments_outlined,
    Color(0xFF0F9D8A),
  ),
  fixedDeposit(
    'Fixed Deposit (FD)',
    EntryType.asset,
    CategoryGroup.fixedIncome,
    Icons.savings_outlined,
    Color(0xFF3B82C4),
  ),
  recurringDeposit(
    'Recurring Deposit (RD)',
    EntryType.asset,
    CategoryGroup.fixedIncome,
    Icons.repeat_rounded,
    Color(0xFF4A7DD6),
  ),
  ppf(
    'PPF',
    EntryType.asset,
    CategoryGroup.fixedIncome,
    Icons.shield_outlined,
    Color(0xFF5B6CC4),
  ),
  epf(
    'EPF',
    EntryType.asset,
    CategoryGroup.fixedIncome,
    Icons.badge_outlined,
    Color(0xFF6A5ACD),
  ),
  nps(
    'NPS',
    EntryType.asset,
    CategoryGroup.fixedIncome,
    Icons.elderly_rounded,
    Color(0xFF7C5CC4),
  ),
  bonds(
    'Bonds / Debt',
    EntryType.asset,
    CategoryGroup.fixedIncome,
    Icons.assignment_outlined,
    Color(0xFF8A6A9E),
  ),
  mutualFunds(
    'Mutual funds',
    EntryType.asset,
    CategoryGroup.marketLinked,
    Icons.pie_chart_outline,
    Color(0xFF0E8F6E),
  ),
  stocks(
    'Stocks',
    EntryType.asset,
    CategoryGroup.marketLinked,
    Icons.show_chart_rounded,
    Color(0xFF17795E),
  ),
  etfs(
    'ETFs',
    EntryType.asset,
    CategoryGroup.marketLinked,
    Icons.stacked_line_chart_rounded,
    Color(0xFF2E7D6B),
  ),
  gold(
    'Gold',
    EntryType.asset,
    CategoryGroup.preciousMetals,
    Icons.workspace_premium_outlined,
    Color(0xFFC08A2E),
  ),
  silver(
    'Silver',
    EntryType.asset,
    CategoryGroup.preciousMetals,
    Icons.blur_circular_outlined,
    Color(0xFF8A93A3),
  ),
  crypto(
    'Crypto',
    EntryType.asset,
    CategoryGroup.crypto,
    Icons.currency_bitcoin_rounded,
    Color(0xFFE08A2E),
  ),
  realEstate(
    'Real estate',
    EntryType.asset,
    CategoryGroup.realAssets,
    Icons.home_work_outlined,
    Color(0xFF7A5C3E),
  ),
  plot(
    'Plot / Land',
    EntryType.asset,
    CategoryGroup.realAssets,
    Icons.landscape_outlined,
    Color(0xFF6B7D3A),
  ),
  vehicle(
    'Vehicle',
    EntryType.asset,
    CategoryGroup.realAssets,
    Icons.directions_car_outlined,
    Color(0xFF4F6D7A),
  ),
  otherAsset(
    'Other',
    EntryType.asset,
    CategoryGroup.other,
    Icons.category_outlined,
    Color(0xFF6B7280),
  ),
  homeLoan(
    'Home loan',
    EntryType.liability,
    CategoryGroup.loans,
    Icons.home_outlined,
    Color(0xFFB4534B),
  ),
  carLoan(
    'Car loan',
    EntryType.liability,
    CategoryGroup.loans,
    Icons.directions_car_outlined,
    Color(0xFFB4534B),
  ),
  personalLoan(
    'Personal loan',
    EntryType.liability,
    CategoryGroup.loans,
    Icons.person_outline_rounded,
    Color(0xFFB4534B),
  ),
  educationLoan(
    'Education loan',
    EntryType.liability,
    CategoryGroup.loans,
    Icons.school_outlined,
    Color(0xFFB4534B),
  ),
  creditCard(
    'Credit card',
    EntryType.liability,
    CategoryGroup.creditCards,
    Icons.credit_card_outlined,
    Color(0xFFC25E4A),
  ),
  otherLiability(
    'Other',
    EntryType.liability,
    CategoryGroup.loans,
    Icons.receipt_long_outlined,
    Color(0xFF9A6A5A),
  );

  const Category(this.label, this.type, this.group, this.icon, this.color);

  final String label;
  final EntryType type;
  final CategoryGroup group;
  final IconData icon;
  final Color color;

  bool get isFixedDeposit => this == Category.fixedDeposit;
  bool get isRecurringDeposit => this == Category.recurringDeposit;
  bool get isDeposit => isFixedDeposit || isRecurringDeposit;
  bool get isMetal => this == Category.gold || this == Category.silver;
  bool get isLoan =>
      this == Category.homeLoan ||
      this == Category.carLoan ||
      this == Category.personalLoan ||
      this == Category.educationLoan;

  bool get supportsStartDate => type == EntryType.asset;
  bool get supportsMaturity => isDeposit || this == ppf || this == bonds;
  bool get supportsReminder => supportsMaturity;
  bool get supportsInterestRate =>
      isDeposit || this == ppf || this == bonds || isLoan;
  bool get supportsAutoValue => isDeposit || isMetal;

  static Category fromId(String id) {
    return values.firstWhere(
      (category) => category.name == id,
      orElse: () => otherAsset,
    );
  }

  static List<Category> forType(EntryType type) {
    return values.where((category) => category.type == type).toList();
  }
}
