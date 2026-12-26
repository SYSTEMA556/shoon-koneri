import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/reader/episode_slots.dart';

void main() {
  group('話の番号と、話を並べる枠の対応', () {
    test('枠は第1話から順に並び、話の番号が変わっても同じ話は同じ枠にある', () {
      expect(slotOfEpisode(1), 0);
      expect(slotOfEpisode(2), 1);
      expect(slotOfEpisode(120), 119);

      for (final episode in [1, 2, 3, 57, 1000]) {
        expect(episodeAtSlot(slotOfEpisode(episode)), episode);
      }
    });

    test('話の番号が 1 より小さいときは、第1話の枠にする', () {
      expect(slotOfEpisode(0), 0);
      expect(slotOfEpisode(-3), 0);
    });

    test('枠の数は、話の数と同じ', () {
      expect(episodeSlotCount(totalEpisodes: 1, openedEpisode: 1), 1);
      expect(episodeSlotCount(totalEpisodes: 5, openedEpisode: 2), 5);
      expect(episodeSlotCount(totalEpisodes: 300, openedEpisode: 300), 300);
    });

    test('話の数が分からない（開いた話より少ない）ときも、開いた話の枠までは用意する', () {
      expect(episodeSlotCount(totalEpisodes: 1, openedEpisode: 5), 5);
      expect(episodeSlotCount(totalEpisodes: 0, openedEpisode: 1), 1);
    });
  });
}
