import localUnitTest from './LocalUnit.test';
import schedulerTest from './Scheduler.test';
import phonemeTest from './PhonemeData.test';

export default function testsuite() {
  localUnitTest();
  schedulerTest();
  phonemeTest();
}
