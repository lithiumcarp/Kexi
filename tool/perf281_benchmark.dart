import '../lib/domain/models.dart';
import '../lib/domain/calendar.dart';
import '../lib/domain/occurrence_resolver.dart' as current;
import 'perf281_baseline_resolver.dart' as baseline;
void main() {
 final s=ScheduleSnapshot(term:TeachingTerm(id:'t',firstMonday:CalendarDate(2026,10,5),totalWeeks:20),periods:[PeriodSlot(id:'p',label:'p',startMinute:540,endMinute:585,order:0)],courses:[Course(id:'c',fullName:'Synthetic')],rules:[for(var i=0;i<100;i++)MeetingRule(id:'r$i',courseId:'c',weekday:1,slotId:'p',weeks:WeekPattern.range(1,20))]);
 final before=baseline.OccurrenceResolver(s).allOccurrences();
 final after=current.OccurrenceResolver(s).allOccurrences();
 String row(dynamic o)=>'${o.originId}/${o.actualDate}/${o.startMinute}/${o.endMinute}/${o.title}';
 if(before.length!=after.length || before.map(row).join('|')!=after.map(row).join('|')) throw StateError('results differ');
 for(var i=0;i<10;i++){baseline.OccurrenceResolver(s).allOccurrences();current.OccurrenceResolver(s).allOccurrences();}
 final sw=Stopwatch()..start();for(var i=0;i<100;i++){baseline.OccurrenceResolver(s).allOccurrences();}sw.stop();final old=sw.elapsedMicroseconds;
 sw.reset();sw.start();for(var i=0;i<100;i++){current.OccurrenceResolver(s).allOccurrences();}sw.stop();
 print('Windows Dart JIT, synthetic occurrences=${after.length}, iterations=100, oldUs=$old, cachedUs=${sw.elapsedMicroseconds}, resultsEqual=true. Not device FPS.');
}
