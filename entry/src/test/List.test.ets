import localUnitTest from './LocalUnit.test';
import rssServiceTest from './RssService.test';

export default function testsuite() {
  localUnitTest();
  rssServiceTest();
}
