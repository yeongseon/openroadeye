package kr.justice.poc;
import org.junit.Test;
import static org.junit.Assert.*;
public class PlateTextTest {
 @Test public void acceptsFormatOnly(){assertEquals("123가4567",PlateText.candidate("123 가 4567"));assertEquals("12나3456",PlateText.candidate("12나3456"));}
 @Test public void rejectsIncomplete(){assertNull(PlateText.candidate("123가456"));assertNull(PlateText.candidate("12344567"));assertNull(PlateText.candidate("1234가5678"));}
}
