import { describe, it, expect } from '@ohos/hypium';
import { parseFeedForTest, parseFeedXmlForTest } from '../main/ets/RssService';

export default function rssServiceTest() {
  describe('rssServiceTest', () => {
    it('parses rss feed with namespaced fields through xml parser', 0, () => {
      const xml: string = '<?xml version="1.0" encoding="UTF-8"?>' +
        '<rss version="2.0" xmlns:content="http://purl.org/rss/1.0/modules/content/" xmlns:dc="http://purl.org/dc/elements/1.1/">' +
        '<channel>' +
        '<title>测试源</title>' +
        '<description><![CDATA[源描述]]></description>' +
        '<item>' +
        '<title><![CDATA[第一篇文章]]></title>' +
        '<link>https://example.com/a/1</link>' +
        '<content:encoded><![CDATA[<p>正文内容<img src="/cover.png"/></p>]]></content:encoded>' +
        '<dc:date>2026-06-28T10:00:00Z</dc:date>' +
        '</item>' +
        '</channel>' +
        '</rss>';

      const result = parseFeedXmlForTest('https://example.com/feed.xml', xml);

      expect(result.source.title).assertEqual('测试源');
      expect(result.articles.length).assertEqual(1);
      expect(result.articles[0].title).assertEqual('第一篇文章');
      expect(result.articles[0].link).assertEqual('https://example.com/a/1');
      expect(result.articles[0].summary).assertEqual('正文内容');
      expect(result.articles[0].imageUrl).assertEqual('https://example.com/cover.png');
    });

    it('parses atom alternate link regardless of attribute order', 0, () => {
      const xml: string = '<feed xmlns="http://www.w3.org/2005/Atom">' +
        '<title>Atom 测试源</title>' +
        '<subtitle>Atom 描述</subtitle>' +
        '<entry>' +
        '<title>Atom 文章</title>' +
        '<link href="https://example.com/atom/1" type="text/html" rel="alternate"/>' +
        '<summary>Atom 摘要</summary>' +
        '<updated>2026-06-28T11:00:00Z</updated>' +
        '</entry>' +
        '</feed>';

      const result = parseFeedXmlForTest('https://example.com/atom.xml', xml);

      expect(result.source.title).assertEqual('Atom 测试源');
      expect(result.source.description).assertEqual('Atom 描述');
      expect(result.articles.length).assertEqual(1);
      expect(result.articles[0].title).assertEqual('Atom 文章');
      expect(result.articles[0].link).assertEqual('https://example.com/atom/1');
      expect(result.articles[0].summary).assertEqual('Atom 摘要');
    });

    it('falls back to old field parser when xml parser finds no standard articles', 0, () => {
      const xml: string = '<rss><channel>' +
        '<title>兼容源</title>' +
        '<group>' +
        '<item>' +
        '<title>旧逻辑文章</title>' +
        '<link>https://example.com/legacy/1</link>' +
        '<description>旧逻辑摘要</description>' +
        '</item>' +
        '</group>' +
        '</channel></rss>';

      const result = parseFeedForTest('https://example.com/legacy.xml', xml);

      expect(result.source.title).assertEqual('兼容源');
      expect(result.articles.length).assertEqual(1);
      expect(result.articles[0].title).assertEqual('旧逻辑文章');
      expect(result.articles[0].summary).assertEqual('旧逻辑摘要');
    });
  });
}
