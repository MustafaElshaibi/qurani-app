import 'package:flutter_test/flutter_test.dart';

import '../support/harness.dart';

const email = 'reader@example.com', password = 'Correct-Horse1';

Future<Rig> open(FakeCloud cloud) async {
  final rig = Rig(cloud: cloud);
  await rig.services.content.refresh();
  rig.services.account.start();
  return rig;
}

void main() {
  test('what is saved here joins the account and reaches another device', () async {
    final cloud = FakeCloud(), one = await open(cloud);
    one.services.library.toggleFavorite(one.track(102, 112));
    final list = one.services.library.createPlaylist('Evening');
    one.services.library.toggleInPlaylist(list, one.track(5, 67));
    await cloud.signIn(email, password);
    await settle(20);
    expect(cloud.data['favorites']!.single['track_id'], '102-112');
    expect(cloud.data['playlists']!.single['name'], 'Evening');

    final two = await open(FakeCloud()..data.addAll(cloud.data));
    await two.cloud!.signIn(email, password);
    await settle(20);
    expect(two.services.library.favorites.single.track.id, '102-112');
    expect(two.services.library.playlists.single.tracks.single.id, '5-67');
    expect(two.services.account.user!.name, 'Reader');
  });

  test('with no connection, changes wait and are sent later', () async {
    final cloud = FakeCloud(), rig = await open(cloud);
    await cloud.signIn(email, password);
    await settle(20);
    cloud.down = true;
    rig.services.library.toggleFavorite(rig.track(102, 1));
    expect(await rig.services.account.sync(), false);
    cloud.down = false;
    expect(await rig.services.account.sync(), true);
    expect(cloud.data['favorites']!.length, 1);
    rig.services.library.toggleFavorite(rig.track(102, 1));
    await rig.services.account.sync();
    expect(cloud.data['favorites'], isEmpty);
  });

  test('signing out leaves nothing of the account on the device, and keeps the downloads', () async {
    final cloud = FakeCloud(), rig = await open(cloud);
    await rig.services.downloads.start();
    rig.downloader.auto = true;
    await rig.services.downloads.add([rig.track(102, 112)]);
    await cloud.signIn(email, password);
    await settle(20);
    rig.services.library.toggleFavorite(rig.track(102, 112));
    expect(await rig.services.account.signOut(), true);
    await settle(20);
    expect([rig.services.account.user, rig.services.library.favorites.length, rig.services.downloads.ready.length], [null, 0, 1]);
    expect(cloud.data['favorites']!.length, 1);
  });
}
