import 'package:flutter_test/flutter_test.dart';
import 'package:shravanam/data/lecture_meta.dart';
import 'package:shravanam/data/models.dart';

void main() {
  group('topic-wise filenames', () {
    test('Srimad-Bhagavatam with verse, place and date', () {
      final m = parseLectureFilename(
          'SP_SB_3-25-37_Bombay_1974-12-06_The_Devotional_Position.mp3');
      expect(m.kind, Kinds.sb);
      expect(m.ref, '3.25.37');
      expect(m.place, 'Bombay');
      expect(m.date, '1974-12-06');
      expect(m.title, 'The Devotional Position');
      expect(m.year, 1974);
    });

    test('Bhagavad-gita chapter and verse', () {
      final m = parseLectureFilename(
          'SP_BG_02-25_London_1973-08-28_Relieving_Our_Bodily_Burden.mp3');
      expect(m.kind, Kinds.bg);
      expect(m.ref, '2.25');
      expect(m.place, 'London');
      expect(m.title, 'Relieving Our Bodily Burden');
    });

    test('Caitanya-caritamrta lila is expanded', () {
      final m = parseLectureFilename(
          'SP_CC_M_20-154_New_York_1966-12-07_Can_There_Be_Peace_Without--etc.mp3');
      expect(m.kind, Kinds.cc);
      expect(m.ref, 'Madhya 20.154');
      expect(m.place, 'New York');
      expect(m.title, endsWith('…'));
    });

    test('morning walk without a title', () {
      final m = parseLectureFilename('SP_Morning_Walk_-_Rome_1974-05-27.mp3');
      expect(m.kind, Kinds.walk);
      expect(m.place, 'Rome');
      expect(m.date, '1974-05-27');
      expect(m.title, isNull);
    });

    test('room conversation keeps its title', () {
      final m = parseLectureFilename(
          'SP_Room_Conversation_Vrindavan_1976-09-04_Happy_Within_Yourself.mp3');
      expect(m.kind, Kinds.conversation);
      expect(m.place, 'Vrindavan');
      expect(m.title, 'Happy Within Yourself');
    });

    test('numbered story has no date', () {
      final m = parseLectureFilename('SP_Story_26_Lady_carrying_sticks_on_head.mp3');
      expect(m.kind, Kinds.story);
      expect(m.ref, 'Story 26');
      expect(m.date, isNull);
      expect(m.title, 'Lady carrying sticks on head');
    });

    test('Krsna book dictation chapter', () {
      final m = parseLectureFilename(
          'SP_Krsna_Book_Dict_84_-_The_Sacrifices_Performed_by_Vasudeva.mp3');
      expect(m.kind, Kinds.kb);
      expect(m.ref, 'Chapter 84');
      expect(m.title, 'The Sacrifices Performed by Vasudeva');
    });

    test('Isopanisad mantra number', () {
      final m = parseLectureFilename(
          'SP_Isopanisad_15_Los_Angeles_1970-05-18_The_Senses_Defanged.mp3');
      expect(m.kind, Kinds.iso);
      expect(m.ref, 'Mantra 15');
      expect(m.place, 'Los Angeles');
    });

    test('Gita recitation chapter', () {
      final m = parseLectureFilename('SP_BG_Recitation_Chapter-08_-_Sanskrit.mp3');
      expect(m.kind, Kinds.bgRecitation);
      expect(m.ref, 'Chapter 8');
    });

    test('uppercase extension is handled', () {
      final m = parseLectureFilename(
          'SP_Departure_Lecture_Honolulu_1975-06-20.MP3');
      expect(m.kind, Kinds.departure);
      expect(m.place, 'Honolulu');
    });
  });

  group('month-wise filenames', () {
    test('hyphenated Bhagavatam with trailing city in capitals', () {
      final m = parseLectureFilename('SB-03-26-23-24_1975-01-01-BOMBAY.MP3');
      expect(m.kind, Kinds.sb);
      expect(m.ref, '3.26.23-24');
      expect(m.date, '1975-01-01');
      expect(m.place, 'Bombay');
    });

    test('city code before the date is expanded', () {
      final m = parseLectureFilename(
          'SB_1-16-11_LA_1974-01-08_Subduing_the_Demons.mp3');
      expect(m.kind, Kinds.sb);
      expect(m.place, 'Los Angeles');
      expect(m.title, 'Subduing the Demons');
    });

    test('conversation with a numbered sub-code', () {
      final m = parseLectureFilename('Conv_1977-01-28_R2-BHUBANESWAR.MP3');
      expect(m.kind, Kinds.conversation);
      expect(m.place, 'Bhubaneswar');
      expect(m.note, 'Conversation 2');
    });

    test('evening walk is distinguished from morning walk', () {
      final m = parseLectureFilename('Conv_1976-08-04_EW-NEW MAYAPUR.MP3');
      expect(m.kind, Kinds.eveningWalk);
      expect(m.place, 'New Mayapur');
    });

    test('walk prefix with trailing city', () {
      final m = parseLectureFilename('Walk_1975-08-04_MW-DETROIT.MP3');
      expect(m.kind, Kinds.walk);
      expect(m.place, 'Detroit');
    });

    test('room conversation code with city code', () {
      final m = parseLectureFilename('RC_TOK_1975-01-27_Mixture_Means_Mixer.mp3');
      expect(m.kind, Kinds.conversation);
      expect(m.place, 'Tokyo');
      expect(m.title, 'Mixture Means Mixer');
    });

    test('Hindi lectures are flagged', () {
      final m = parseLectureFilename('SB-07-09-10_1976-02-17_SB-Hi-MAYAPUR.MP3');
      expect(m.language, 'Hindi');
    });
  });

  group('degrades gracefully', () {
    test('unknown shapes still produce a kind', () {
      final m = parseLectureFilename('some_unexpected_file.mp3');
      expect(m.kind, Kinds.lecture);
      expect(m.date, isNull);
    });

    test('topic folder is used as a hint when the name says nothing', () {
      final m = parseLectureFilename('unknown.mp3', topicHint: 'Morning Walk');
      expect(m.kind, Kinds.walk);
    });

    test('dates outside the plausible range are ignored', () {
      final m = parseLectureFilename('SP_Lecture_London_2024-01-01_Title.mp3');
      expect(m.date, isNull);
    });
  });

  group('search normalisation', () {
    test('strips diacritics so ASCII queries match', () {
      expect(normalizeForSearch('Śrīmad-Bhāgavatam'), 'srimad bhagavatam');
      expect(normalizeForSearch("Kṛṣṇa's mercy"), 'krsnas mercy');
    });

    test('punctuation becomes single spaces', () {
      expect(normalizeForSearch('SB 1.2.6 — Bombay'), 'sb 1 2 6 bombay');
    });
  });

  group('folder names', () {
    test('numeric prefixes and underscores are removed', () {
      expect(prettifySegment('01_-_Topic_wise'), 'Topic wise');
      expect(prettifySegment('Chapter-08'), 'Chapter 8');
      expect(prettifySegment('Canto-01'), 'Canto 1');
      expect(prettifySegment('07'), '7');
    });

    test('the source misspelling of February is corrected', () {
      expect(prettifySegment('02_-_Feburary'), 'February');
    });

    test('topics get readable display names', () {
      expect(folderDisplayName('Room_Conversation'), 'Conversations');
      expect(folderDisplayName('Srimad_Bhagavatam'), Kinds.sb);
    });
  });

  group('Lecture', () {
    const path = '/01_-_Srila_Prabhupada/01_-_Lectures/01_-_English/01_-_Topic_wise/'
        'Srimad_Bhagavatam/Canto-03/SP_SB_3-25-37_Bombay_1974-12-06_The_Devotional_Position.mp3';

    test('builds a streaming URL that encodes each segment', () {
      final lecture = Lecture.fromPath(path: path, sizeBytes: 5000000);
      expect(lecture.streamUri.host, Source.host);
      expect(lecture.streamUri.scheme, 'https');
      expect(lecture.streamUri.toString(), contains('SP_SB_3-25-37_Bombay'));
      expect(lecture.streamUri.toString(), isNot(contains(' ')));
    });

    test('encodes spaces in filenames', () {
      final lecture = Lecture.fromPath(
        path: '/01_-_Srila_Prabhupada/01_-_Lectures/01_-_English/02_-_Month_wise/'
            '01_-_January/01/Conv_1977-01-28_R2-NEW MAYAPUR.MP3',
        sizeBytes: 1000,
      );
      expect(lecture.streamUri.toString(), contains('NEW%20MAYAPUR'));
    });

    test('title falls back to reference and place when unnamed', () {
      final lecture = Lecture.fromPath(
        path: '/a/b/SP_Morning_Walk_-_Rome_1974-05-27.mp3',
        sizeBytes: 1000,
      );
      expect(lecture.title, contains('Rome'));
      expect(lecture.subtitle, contains('27 May 1974'));
    });

    test('search blob covers scripture aliases and place', () {
      final lecture = Lecture.fromPath(path: path, sizeBytes: 1000);
      expect(lecture.searchBlob, contains('bhagavatam'));
      expect(lecture.searchBlob, contains('bombay'));
      expect(lecture.searchBlob, contains('december'));
    });

    test('estimates duration from file size', () {
      final lecture = Lecture.fromPath(path: path, sizeBytes: 4000 * 60 * 30);
      expect(lecture.estimatedDuration.inMinutes, 30);
    });
  });
}
