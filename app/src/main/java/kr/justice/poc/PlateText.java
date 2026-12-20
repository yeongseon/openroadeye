package kr.justice.poc;
import java.util.regex.*;
final class PlateText {
    private static final Pattern PLATE=Pattern.compile("(?<![0-9])[0-9]{2,3}[가-힣][0-9]{4}(?![0-9])");
    static String candidate(String raw){Matcher m=PLATE.matcher(raw.replaceAll("\\s+",""));return m.find()?m.group():null;}
}
