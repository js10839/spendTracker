// KO: 가계부를 확인해 달력 컨트롤러를 초기화하고, 카드 사이클 조회와 거래·수입 요청을 각 저장소에 연결한다. | EN: Resolves the ledger, initializes the calendar controller, and connects card cycle, transaction, and income operations to their data sources.

import '../data/ledgers/ledger_repository.dart';
import '../data/categories/category_repository.dart';
import '../data/transactions/transaction_repository.dart';
import '../data/income/income_repository.dart';
import '../models/income_models.dart';
import '../models/manual_transaction.dart';
import '../models/transaction_search.dart';
import 'calendar_controller.dart';
import '../data/calendar/calendar_data_source.dart';
import '../core/date_only.dart';
import '../models/calendar_models.dart';

/// 가계부 조회와 달력 컨트롤러 생성을 홈 화면에서 분리한다.
class CalendarAccess {
  const CalendarAccess({required this.ledgers, required this.dataSource});
  static CalendarAccess? instance;
  final LedgerRepository ledgers;
  final CalendarDataSource dataSource;

  /// 거래 품목의 카테고리 이름을 서버에서 조회한다.
  Future<Map<String, String>> loadCategoryNames() => CategoryRepository(ledgers.api).listNames();

  /// 홈 검색을 거래 저장소에 위임한다.
  Future<TransactionSearchResult> searchTransactions(String ledgerId, DateTime start, DateTime end, String query, String? paymentMethodId) => TransactionRepository(ledgers.api).search(ledgerId, start, end, query, paymentMethodId);

  /// 거래 메모 저장을 거래 저장소에 위임한다.
  Future<void> updateTransactionMemo(String ledgerId, String transactionId, String text) => TransactionRepository(ledgers.api).updateMemo(ledgerId, transactionId, text);

  /// 거래와 품목 수정을 거래 저장소에 위임한다.
  Future<void> updateTransaction(String ledgerId, String transactionId, ManualTransaction transaction) => TransactionRepository(ledgers.api).update(ledgerId, transactionId, transaction);

  /// 거래 삭제를 저장소에 위임한다.
  Future<void> deleteTransaction(String ledgerId, String transactionId) => TransactionRepository(ledgers.api).delete(ledgerId, transactionId);

  /// 삭제된 거래의 복구를 저장소에 위임한다.
  Future<void> undoDeleteTransaction(String ledgerId, String transactionId) => TransactionRepository(ledgers.api).undoDelete(ledgerId, transactionId);

  /// 예정 수입 조회를 수입 저장소에 위임한다.
  Future<List<IncomePlan>> loadIncomePlans(String ledgerId) => IncomeRepository(ledgers.api).listPlans(ledgerId);

  /// 급여 일정 수정을 수입 저장소에 위임한다.
  Future<void> updatePaycheckPlan(String ledgerId, String planId, PaycheckPlanInput input) => IncomeRepository(ledgers.api).updatePaycheckPlan(ledgerId, planId, input);

  /// 예정 수입 삭제를 수입 저장소에 위임한다.
  Future<void> deleteIncomePlan(String ledgerId, String planId) => IncomeRepository(ledgers.api).deletePlan(ledgerId, planId);

  /// 실제 수입 입력을 수입 저장소에 위임한다.
  Future<void> createIncomeRecord(String ledgerId, IncomeRecordInput input) => IncomeRepository(ledgers.api).createRecord(ledgerId, input);

  /// 사용자가 확인한 수입 회차를 확정한다.
  Future<void> confirmIncomePlan(String ledgerId, IncomePlan plan, {int? amountCents}) => IncomeRepository(ledgers.api).confirmPlan(ledgerId, plan, amountCents: amountCents);

  /// 거래 입력에 필요한 결제수단을 전체 달력 데이터에서 조회할 때 사용한다.
  Future<CalendarPeriod> loadMonth(String ledgerId, DateTime month) => dataSource.loadCalendar(ledgerId: ledgerId, anchorDate: month);

  /// 등록된 카드의 오늘 기준 명세서 기간을 서버에서 가져온다.
  Future<CalendarWindow> loadCurrentCardCycle(String paymentMethodId) async {
    final period = await dataSource.loadCalendar(
      ledgerId: await loadLedgerId(),
      anchorDate: calendarDate(DateTime.now()),
      paymentMethodId: paymentMethodId,
    );
    return period.window;
  }

  /// 달력을 열지 않고 현재 MVP의 단일 가계부 ID를 찾는다.
  Future<String> loadLedgerId() async {
    final available = await ledgers.list();
    // 공유 가계부 도입 시 선택 정책을 정하기 전에는 임의로 고르지 않는다.
    if (available.length != 1) throw StateError('Expected one accessible ledger');
    return available.single.id;
  }

  /// 가계부를 조회한 뒤 달력을 준비한다.
  Future<CalendarController> open() async {
    final controller = CalendarController(ledgerId: await loadLedgerId(), dataSource: dataSource);
    await controller.refresh();
    return controller;
  }
}
