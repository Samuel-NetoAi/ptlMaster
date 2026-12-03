import 'package:apptvsim/app/channel_page_contract.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('navegação canônica possui as mesmas quatro páginas da bottom bar', () {
    expect(ChannelPage.values, [
      ChannelPage.home,
      ChannelPage.live,
      ChannelPage.explore,
      ChannelPage.profile,
    ]);
    expect(ChannelPageContract.pages.keys, ChannelPage.values);
    expect(
      ChannelPageContract.forPage(
        ChannelPage.home,
      ).requiredSections.map((section) => section.role),
      ['hero', 'exclusives', 'topTen', 'continueWatching'],
    );
  });
}
