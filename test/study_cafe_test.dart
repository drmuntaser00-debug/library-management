import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/data/database/app_database.dart';
import 'package:library_management/data/repositories/study_cafe_repository.dart';
import 'package:library_management/data/repositories/subscriber_repository.dart';
import 'package:library_management/models/study_cafe_models.dart';
import 'package:library_management/services/study_cafe/study_cafe_rules.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  group('Ù‚ÙˆØ§Ø¹Ø¯ Ù…ÙƒØªØ¨Ø© Ø§Ù„Ù…Ø°Ø§ÙƒØ±Ø© (Ø¯Ù„Ø§Ù„ Ù†Ù‚ÙŠØ©)', () {
    test('ØªØ­Ù„ÙŠÙ„ ÙƒÙˆØ¯ QR Ù„Ù„Ø¹Ø¶ÙˆÙŠØ©', () {
      expect(studyMemberQrCode(42), 'STUDY-MEMBER-42');
      expect(parseStudyMemberQr('STUDY-MEMBER-42'), 42);
      expect(parseStudyMemberQr('  STUDY-MEMBER-7 '), 7);
      expect(parseStudyMemberQr('17'), 17);
      expect(parseStudyMemberQr('hello'), isNull);
      expect(parseStudyMemberQr('STUDY-MEMBER-x'), isNull);
      expect(parseStudyMemberQr('0'), isNull);
    });

    test('Ø§Ù„ÙØ§ØªÙˆØ±Ø©: Ø¨Ø§Ù„Ø³Ø§Ø¹Ø© Ø­ØªÙ‰ Ø³Ø§Ø¹ØªÙŠÙ†ØŒ ÙˆØªØªØ­ÙˆÙ„ Ù„Ù„ÙŠÙˆÙ…ÙŠ Ø¨Ø¹Ø¯ Ø§Ù„Ø­Ø¯', () {
      final oneHour = calculateVisitBilling(
        durationMinutes: 60,
        hourlyRate: 20,
        dailyRate: 60,
      );
      expect(oneHour.convertedToDaily, isFalse);
      expect(oneHour.hours, 1);
      expect(oneHour.amount, 20);
      expect(oneHour.billingType, 'hourly');

      final partial = calculateVisitBilling(
        durationMinutes: 61,
        hourlyRate: 20,
        dailyRate: 60,
      );
      expect(partial.hours, 2);
      expect(partial.amount, 40);

      // 120 Ø¯Ù‚ÙŠÙ‚Ø© Ø¨Ø§Ù„Ø¶Ø¨Ø· Ù…Ø§ Ø²Ø§Ù„Øª Ø¨Ø§Ù„Ø³Ø§Ø¹Ø© (Ø§Ù„ØªØ­ÙˆÙŠÙ„ Ø¨Ø¹Ø¯ ØªØ¬Ø§ÙˆØ² Ø§Ù„Ø­Ø¯).
      final twoHours = calculateVisitBilling(
        durationMinutes: 120,
        hourlyRate: 20,
        dailyRate: 60,
      );
      expect(twoHours.convertedToDaily, isFalse);
      expect(twoHours.amount, 40);

      final over = calculateVisitBilling(
        durationMinutes: 121,
        hourlyRate: 20,
        dailyRate: 60,
      );
      expect(over.convertedToDaily, isTrue);
      expect(over.amount, 60);
      expect(over.billingType, 'daily');

      final zero = calculateVisitBilling(
        durationMinutes: 0,
        dailyRate: 60,
        hourlyRate: 20,
      );
      expect(zero.hours, 1);
      expect(zero.amount, 20);
    });

    test('Ø§Ù„ØªØ§Ø¨ Ø§Ù„Ù…ÙØªÙˆØ­ ÙŠÙ…Ù†Ø¹ Ø§Ù„Ø®Ø±ÙˆØ¬ ÙÙ‚Ø·6 Ù„Ùˆ Ø¹Ù„ÙŠÙ‡ Ù…Ø¨Ù„ØºrÂ‚’°¢W‡V7B†—5F$&Æö6¶–ætW†—Bƒ’Â—4fÇ6R“°¢W‡V7B†—5F$&Æö6¶–ætW†—Bƒã’Â—4fÇ6R“°¢W‡V7B†—5F$&Æö6¶–ætW†—BƒR’Â—5G'VR“°¢Ò“° ¢FW7B‚}‹ŠıŠ}ŠòŠ}˜MŠ}‹MŠ­‹Š}˜2˜Š}˜MŠÍ˜M‹=Š’rÂ‚’°¢f–æÂæ÷rÒFFUF–ÖRƒ##bÂ"Â#BÂ"Â“°¢W‡V7B†ÖVÖ&W'6†—6÷VçFF÷väÆ&VÂ†çVÆÂÂæ÷r’Â}ŠŠı˜˜bŠ}‹MŠ­‹Š}˜2r“°¢W‡V7B†ÖVÖ&W'6†—6÷VçFF÷väÆ&VÂ†æ÷rç7V'G&7B†6öç7BGW&F–öâ†F—3¢’’Âæ÷r’Â}˜]˜mŠ­˜}˜¢r“°¢W‡V7B†ÖVÖ&W'6†—6÷VçFF÷väÆ&VÂ†æ÷ræFB†6öç7BGW&F–öâ†F—3¢"Â†÷W'3¢2’’Âæ÷r’Âs"˜â3£r“°¢W‡V7B†ÖVÖ&W'6†—6÷VçFF÷väÆ&VÂ†æ÷ræFB†6öç7BGW&F–öâ††÷W'3¢RÂÖ–çWFW3¢r’’Âæ÷r’ÂsS£rr“°¢W‡V7B‡f—6—DVÆ6VDÆ&VÂ†æ÷rç7V'G&7B†6öç7BGW&F–öâ††÷W'3¢ÂÖ–çWFW3¢"Â6V6öæG3¢2’’Âæ÷r’Âs£#£2r“°¢Ò“° ¢FW7B‚}‹=Š}‹Š’Š}˜M‹‹˜Š’˜]˜bŠ}˜MŠ]Šİ‹]Š}Šm˜­Š}Š¢rÂ‚’°¢6öç7B7FG2Ò7GVG•7FG2‡V´†÷W'3¢Æ–çBÂ–çCç³“¢"Âs¢’Â#¢GÒ“°¢W‡V7B‡7FG2çV´†÷W"Âr“°¢W‡V7B†6öç7B7GVG•7FG2‚’çV´†÷W"ÂÓ“°¢Ò“°¢Ò“° ¢w&÷W‚}˜]‹=Š­˜Šı‹’˜]˜=Š­ŠŠ’Š}˜M˜]‹Š}˜=‹Š’˜-Š}‹ŠıŠ’Š˜­Š}˜mŠ}Š¢˜‹˜M˜­Š’’rÂ‚’°¢ÆFRFF&6RFF&6S°¢ÆFR7GVG”6fU&W÷6—F÷'’&W÷6—F÷'“°¢ÆFR7V'67&–&W%&W÷6—F÷'’7V'67&–&W'3° ¢6WEW‚‚’7–æ2°¢FF&6RÒv—BFF&6Ræ÷Vâ€¢Fƒ¢–äÖVÖ÷'”FF&6UF‚À¢f7F÷'“¢FF&6Tf7F÷'”ff’À¢“°¢&W÷6—F÷'’Ò7GVG”6fU&W÷6—F÷'’†FF&6R“°¢7V'67&–&W'2Ò7V'67&–&W%&W÷6—F÷'’†FF&6R“°¢Ò“° ¢FV$F÷vâ‚‚’7–æ2°¢v—BFF&6Ræ6Æ÷6R‚“°¢Ò“° ¢FW7B‚u66†VÖc‚˜­˜m‹MŠbŠÍŠıŠ}˜˜BŠ}˜M˜]˜=Š­ŠŠ’Š}˜MŠí˜]‹=Š’rÂ‚’7–æ2°¢f–æÂF&ÆW2Òv—BFF&6RæF"ç&uVW'’€¢%4TÄT5BæÖRe$ôÒ7Æ—FUöÖ7FW"t„U$RG—RÒwF&ÆRräBæÖR”â ¢"‚w7GVG•÷6VG2rÂw7GVG•÷f—6—G2rÂw7GVG•÷F'2rÂw7GVG•÷F%ö—FV×2rÂw7GVG•ö6ÖW&2r’"À¢“°¢W‡V7B‡F&ÆW2æÆVæwF‚ÂR“°¢Ò“° ¢FW7B‚}ŠıŠí˜˜B‹˜M˜’˜=‹‹=˜­ˆÂ˜]ŠÍ˜]˜‹’Š}˜MŠ­Š}ŠˆÂ˜]˜m‹’Š}˜MŠí‹˜ŠÍˆÂŠ­‹=˜˜­Š’˜m˜-Šı˜­ŠˆÂŠ½˜RŠí‹˜ŠÂŠŠ}˜M‹=Š}‹Š’rÂ‚’7–æ2°¢f–æÂÖVÖ&W"Òv—B7V'67&–&W'2æ7&VFU7V'67&–&W"†æÖS¢}Š=Šİ˜]Šòr“°¢f–æÂÖVÖ&W$–BÒÖVÖ&W"æ–B°¢f–æÂ6VBÒv—B&W÷6—F÷'’æ7&VFU6VB†6öFS¢trÂæÖS¢}‹MŠŠ}˜2r“°¢f–æÂ'&æ6„–BÒ6VBæ'&æ6„–C°¢f–æÂCÒFFUF–ÖRææ÷r‚’ç7V'G&7B†6öç7BGW&F–öâ††÷W'3¢B’“° ¢f–æÂf—6—BÒv—B&W÷6—F÷'’æ6†V6´–â€¢ÖVÖ&W$–C¢ÖVÖ&W$–BÀ¢6VD–C¢6VBæ–BÀ¢'&æ6„–C¢'&æ6„–BÀ¢C¢CÀ¢“°¢W‡V7B‡f—6—Bæ–BÂ—4æ÷DçVÆÂ“°¢W‡V7B‡f—6—Bæ—4÷VâÂ—5G'VR“° ¢f"6VG2Òv—B&W÷6—F÷'’æÆ—7E6VG2†'&æ6„–C¢'&æ6„–B“°¢W‡V7B‡6VG2ç6–ævÆRæ—4ö67W–VBÂ—5G'VR“°¢W‡V7B‡6VG2ç6–ævÆRæ7W'&VçDÖVÖ&W$–BÂÖVÖ&W$–B“° ¢v—B&W÷6—F÷'’æFEF$—FVÒ€¢ÖVÖ&W$–C¢ÖVÖ&W$–BÀ¢&öGV7DæÖS¢}˜-˜}˜Š’rÀ¢Væ—E&–6S¢#RÀ¢VçF—G“¢"À¢f—6—D–C¢f—6—Bæ–BÀ¢'&æ6„–C¢'&æ6„–BÀ¢“°¢v—B&W÷6—F÷'’æFEF$—FVÒ€¢ÖVÖ&W$–C¢ÖVÖ&W$–BÀ¢&öGV7DæÖS¢}˜=‹˜Š}‹=˜˜brÀ¢Væ—E&–6S¢RÀ¢VçF—G“¢À¢'&æ6„–C¢'&æ6„–BÀ¢“°¢f–æÂF"Òv—B&W÷6—F÷'’ævWD÷VåF"†ÖVÖ&W$–B“°¢W‡V7B‡F"Â—4æ÷DçVÆÂ“°¢W‡V7B‡F"çF÷FÂÂcR“°¢f–æÂ—FV×2Òv—B&W÷6—F÷'’çF$—FV×2‡F"æ–B“°¢W‡V7B†—FV×2æÆVæwF‚Â"“°¢W‡V7B†—FV×2æföÆCÆF÷V&ÆSâƒÂ‡7VÒÂ—FVÒ’Óâ7VÒ²—FVÒçF÷FÂ’ÂcR“° ¢òòŠ}˜MŠí‹˜ŠÂ˜]˜]˜½‚˜Š}˜MŠ­Š}Š‚‹˜M˜­˜r˜]Š˜M‹¢à¢v—BW‡V7DÆFW"€¢&W÷6—F÷'’æ6†V6´÷WB‡f—6—D–C¢f—6—Bæ–B’À¢F‡&÷w4†—4Å7GVG”÷VåF$W†6WF–öãâ‚’’À¢“° ¢v—B&W÷6—F÷'’ç6WGFÆUF"‡F$–C¢F"æ–BÂ–ÖVçDÖWF†öC¢v66‚rÂ'&æ6„–C¢'&æ6„–B“°¢W‡V7B†v—B&W÷6—F÷'’ævWD÷VåF"†ÖVÖ&W$–B’Â—4çVÆÂ“°¢f–æÂ6ÆW2Òv—BFF&6RæF"çVW'’‚w6ÆW2rÂv†W&S¢&–çfö–6UöçVÖ&W"Ä”´Ru5BÒRr"“°¢W‡V7B‡6ÆW2æÆVæwF‚Â“°¢f–æÂ6ÆT—FV×2Òv—BFF&6RæF"çVW'’‚w6ÆUö—FV×2r“°¢W‡V7B‡6ÆT—FV×2æÆVæwF‚Â"“° ¢òòcŠı˜-ˆí˜-Š“¢ŠŠ}˜M‹=Š}‹Š’ƒ#’˜˜MŠrŠ­Š­Šİ˜˜B˜M˜­˜˜]˜¢à¢f–æÂ6Æ÷6VBÒv—B&W÷6—F÷'’æ6†V6´÷WB€¢f—6—D–C¢f—6—Bæ–BÀ¢C¢CæFB†6öç7BGW&F–öâ†Ö–çWFW3¢c’’À¢“°¢W‡V7B†6Æ÷6VBç7FGW2Âv6Æ÷6VBr“°¢W‡V7B†6Æ÷6VBæ&–ÆÆ–æuG—RÂv†÷W&Ç’r“°¢W‡V7B†6Æ÷6VBæÖ÷VçBÂ#“°¢W‡V7B†6Æ÷6VBæ6†&vVEFô66÷VçBÂ—4fÇ6R“° ¢6VG2Òv—B&W÷6—F÷'’æÆ—7E6VG2†'&æ6„–C¢'&æ6„–B“°¢W‡V7B‡6VG2ç6–ævÆRæ—4ö67W–VBÂ—4fÇ6R“°¢Ò“° ¢FW7B‚}Š­ŠİŠ}˜˜B‹=Š}‹˜­˜mŠ}˜B˜­Šİ˜™˜B˜M˜M˜­˜˜M˜­ˆ¢˜˜­‹m˜­˜Šı˜­˜mŠ}˜²˜˜­˜ıŠİ‹=Š’˜˜¢Š}˜MŠ­˜-Š}‹˜­‹rÂ‚’7–æ2°¢f–æÂÖVÖ&W"Òv—B7V'67&–&W'2æ7&VFU7V'67&–&W"†æÖS¢}‹=Š}‹Š’r“°¢f–æÂÖVÖ&W$–BÒÖVÖ&W"æ–B°¢f–æÂCÒFFUF–ÖRææ÷r‚’ç7V'G&7B†6öç7BGW&F–öâ††÷W'3¢2’“°¢f–æÂf—6—BÒv—B&W÷6—F÷'’æ6†V6´–â†ÖVÖ&W$–C¢ÖVÖ&W$–BÂC¢C“° ¢f–æÂ6Æ÷6VBÒv—B&W÷6—F÷'’æ6†V6´÷WB€¢f—6—D–C¢f—6—Bæ–BÀ¢C¢CæFB†6öç7BGW&F–öâ†Ö–çWFW3¢3’’À¢“°¢W‡V7B†6Æ÷6VBæ&–ÆÆ–æuG—RÂvF–Ç’r“°¢W‡V7B†6Æ÷6VBæÖ÷VçBÂc“°¢W‡V7B†6Æ÷6VBæ6†&vVEFô66÷VçBÂ—5G'VR“° ¢f–æÂWFFVBÒv—B7V'67&–&W'2ævWD'”–B†ÖVÖ&W$–B“°¢W‡V7B‡WFFVBÂ—4æ÷DçVÆÂ“°¢W‡V7B‡WFFVBæFV'G2Âc“° ¢f–æÂ7FG2Òv—B&W÷6—F÷'’æÆöE7FG2†æ÷s¢FFUF–ÖRææ÷r‚’“°¢W‡V7B‡7FG2çF÷FÅf—6—G2Â“°¢W‡V7B‡7FG2æ6öçfW'FVEf—6—G2Â“°¢W‡V7B‡7FG2æfW&vU7F”Ö–çWFW2Â3“°¢W‡V7B‡7FG2æ÷Våf—6—G46÷VçBÂ“°¢Ò“° ¢FW7B‚}Š}˜MŠí‹˜ŠÂŠŠ­Š}Š‚‹˜M˜’Š}˜MŠİ‹=Š}Š‚Š-ŠÍ˜B’˜­‹˜}‹˜˜¢Š}˜MŠ­˜-Š}‹˜­‹˜=Šİ‹=Š}Š‚‹­˜­‹˜]‹=ŠıŠòrÂ‚’7–æ2°¢f–æÂÖVÖ&W"Òv—B7V'67&–&W'2æ7&VFU7V'67&–&W"†æÖS¢}˜]Šİ˜]Šòr“°¢f–æÂÖVÖ&W$–BÒÖVÖ&W"æ–B°¢f–æÂCÒFFUF–ÖRææ÷r‚’ç7V'G&7B†6öç7BGW&F–öâ††÷W'3¢"’“°¢f–æÂf—6—BÒv—B&W÷6—F÷'’æ6†V6´–â†ÖVÖ&W$–C¢ÖVÖ&W$–BÂC¢C“°¢v—B&W÷6—F÷'’æFEF$—FVÒ€¢ÖVÖ&W$–C¢ÖVÖ&W$–BÀ¢&öGV7DæÖS¢}‹MŠ}˜¢rÀ¢Væ—E&–6S¢3À¢VçF—G“¢À¢f—6—D–C¢f—6—Bæ–BÀ¢“° ¢v—B&W÷6—F÷'’æ6†V6´÷WB€¢f—6—D–C¢f—6—Bæ–BÀ¢C¢CæFB†6öç7BGW&F–öâ†Ö–çWFW3¢3’’À¢Ö&µF$öä7&VF—C¢G'VRÀ¢“° ¢f–æÂ7FG2Òv—B&W÷6—F÷'’æÆöE7FG2†æ÷s¢FFUF–ÖRææ÷r‚’“°¢W‡V7B‡7FG2æ÷VåF'46÷VçBÂ“°¢W‡V7B‡7FG2çVç–DW†—G46÷VçBÂ“°¢W‡V7B‡7FG2çVç–DW†—G5F÷FÂÂ3“° ¢f–æÂWFFVBÒv—B7V'67&–&W'2ævWD'”–B†ÖVÖ&W$–B“°¢W‡V7B‡WFFVBæFV'G2Â3“°¢Ò“° ¢FW7B‚}Š}˜MŠ=‹=‹Š}‹Š­˜ıŠİ˜‹‚˜Š­˜ı˜-‹Š2˜]˜bŠ}˜MŠ]‹ŠıŠ}ŠıŠ}Š¢rÂ‚’7–æ2°¢v—B&W÷6—F÷'’ç6fU&FW2†6öç7B7GVG•&FW2€¢†÷W&Ç•&FS¢#RÀ¢F–Ç•&FS¢sÀ¢ÖöçF†Ç•&FS¢CSÀ¢F–Ç•F‡&W6†öÆDÖ–çWFW3¢SÀ¢’“°¢f–æÂ&FW2Òv—B&W÷6—F÷'’æÆöE&FW2‚“°¢W‡V7B‡&FW2æ†÷W&Ç•&FRÂ#R“°¢W‡V7B‡&FW2æF–Ç•&FRÂs“°¢W‡V7B‡&FW2æÖöçF†Ç•&FRÂCS“°¢W‡V7B‡&FW2æF–Ç•F‡&W6†öÆDÖ–çWFW2ÂS“° ¢v—B&W÷6—F÷'’ç6WE6WGF–ær…7GVG”6fU&W÷6—F÷'’æ´•&÷f–FW"ÂvÆö6Âr“°¢W‡V7B†v—B&W÷6—F÷'’ævWE6WGF–ær…7GVG”6fU&W÷6—F÷'’æ´•&÷f–FW"ÂvæöæRr’ÂvÆö6Âr“°¢Ò“°¢Ò“°§Ğ 