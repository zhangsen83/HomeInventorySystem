import 'package:simpan/features/insights/data/summary_repository.dart';

class FakeSummaryRepository implements SummaryRepository {
  FakeSummaryRepository({this.spent = 486.2, this.wasted = 23.4, this.name = 'Zhang Sen'});
  double spent, wasted;
  String? name;

  @override
  Future<MonthTotals> monthTotals(DateTime day) async => (spent: spent, wasted: wasted);

  @override
  Future<String?> displayName() async => name;
}
