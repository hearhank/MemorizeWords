import localUnitTest from './LocalUnit.test';
import schedulerTest from './Scheduler.test';
import phonemeTest from './PhonemeData.test';
import wordFormsTest from './WordForms.test';
import dictionaryCsvTest from './DictionaryCsv.test';
import dictionaryCleanupTest from './DictionaryCleanup.test';
import dictionaryLookupTest from './DictionaryLookup.test';
import cardDataTest from './CardData.test';
import audioLockTest from './AudioLock.test';
import deadlineQueueTest from './DeadlineQueue.test';
import dirtyFlagsTest from './DirtyFlags.test';
import saveRetryTest from './SaveRetry.test';
import rowDiffTest from './RowDiff.test';
import dictRowTest from './DictRow.test';
import dictionaryIndexTest from './DictionaryIndex.test';
import messageCenterTest from './MessageCenter.test';
import dictionaryMergeTest from './DictionaryMerge.test';
import sessionResumeTest from './SessionResume.test';

export default function testsuite() {
  localUnitTest();
  schedulerTest();
  phonemeTest();
  wordFormsTest();
  dictionaryCsvTest();
  dictionaryCleanupTest();
  dictionaryLookupTest();
  cardDataTest();
  audioLockTest();
  deadlineQueueTest();
  dirtyFlagsTest();
  saveRetryTest();
  rowDiffTest();
  dictRowTest();
  dictionaryIndexTest();
  messageCenterTest();
  dictionaryMergeTest();
  sessionResumeTest();
}
