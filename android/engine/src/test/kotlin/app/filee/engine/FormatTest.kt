package app.filee.engine

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate

// Same cases as tests/logic.test.js, so the web and Android engines agree.
class FormatTest {
    private val now = LocalDate.of(2026, 11, 30)
    private fun field(type: String, id: String = "x", options: List<Option> = emptyList()) =
        Field(id = id, type = type, label = Text("x", "x"), box = Box(0.0, 0.0, 0.1, 0.1), options = options)
    private fun v(type: String, text: String, id: String = "x") = validateAnswer(field(type, id), text, now)
    private fun ok(type: String, text: String, id: String = "x") = (v(type, text, id) as Checked.Ok).value
    private fun err(type: String, text: String, id: String = "x") = (v(type, text, id) as Checked.Bad).error

    /** A valid-looking Aadhaar number for tests: 11 digits plus the Verhoeff check digit. */
    private fun aadhaar(first11: String) = first11 + verhoeffCheckDigit(first11)

    @Test fun `digits from spoken words and Devanagari`() {
        assertEquals("9876", digitsFrom("nine eight seven six"))
        assertEquals("9876543210", digitsFrom("९८७६ ५४३२१०"))
        assertEquals("553", digitsFrom("double five three"))
        assertEquals("987", digitsFrom("नौ आठ सात"))
    }

    @Test fun `dates become DD-MM-YYYY`() {
        assertEquals("15/03/1950", parseDate("15 March 1950", now))
        assertEquals("05/03/1962", parseDate("March 5th, 1962", now))
        assertEquals("15/03/1950", parseDate("15/3/1950", now))
        assertEquals("15/03/1950", parseDate("15-03-50", now))
        assertEquals("15/03/1950", parseDate("15031950", now))
        assertEquals("15/03/1950", parseDate("१५ मार्च १९५०", now))
        assertEquals("15/03/1950", parseDate("one five zero three one nine five zero", now))
        assertNull(parseDate("31 February 1950", now))
        assertNull(parseDate("hello", now))
    }

    @Test fun `future birth date is rejected`() {
        assertEquals("errFuture", err("date", "1 January 2030", id = "dob"))
        assertEquals("01/01/2030", ok("date", "1 January 2030", id = "visit_date"))
    }

    @Test fun `age is worked out from the date of birth`() {
        assertEquals(76, ageFromDob("15/03/1950", now))
        assertEquals(75, ageFromDob("15/12/1950", now))
        assertEquals(76, ageFromDob("30/11/1950", now))
        assertEquals(0, ageFromDob("01/01/2026", now))
        assertNull(ageFromDob("", now))
        assertNull(ageFromDob("31/12/2030", now))
    }

    @Test fun `amount in words, Indian system`() {
        assertEquals("FIVE THOUSAND RUPEES ONLY", amountInWords("5000"))
        assertEquals("FIFTY THOUSAND RUPEES ONLY", amountInWords("50000"))
        assertEquals("ONE LAKH TWENTY FIVE THOUSAND RUPEES ONLY", amountInWords("125000"))
        assertEquals("ONE CRORE RUPEES ONLY", amountInWords("10000000"))
        assertEquals("ONE THOUSAND NINE HUNDRED NINETY NINE RUPEES ONLY", amountInWords("1999"))
        assertEquals("FIFTY THOUSAND", amountInWords("50000", bare = true))
        assertEquals("FIFTY THOUSAND RUPEES", amountInWords("50000", bare = true, rupees = true))
        assertEquals("SEVEN THOUSAND SIX HUNDRED FIFTY RUPEES", amountInWords("7650", bare = true, rupees = true))
        assertNull(amountInWords("0"))
        assertNull(amountInWords("abc"))
        assertEquals("05/11/2026", todayDdMmYyyy(LocalDate.of(2026, 11, 5)))
    }

    @Test fun `phone checks`() {
        assertEquals("9876543210", ok("phone", "98765 43210"))
        assertEquals("9876543210", ok("phone", "+91 9876543210"))
        assertEquals("9876543210", ok("phone", "09876543210"))
        assertEquals("errPhone", err("phone", "12345 67890"))
        assertEquals("errPhone", err("phone", "98765"))
    }

    @Test fun `aadhaar length and checksum, pincode`() {
        val good = aadhaar("23412341234")
        assertTrue(aadhaarValid(good))
        assertEquals(good, ok("aadhaar", good.chunked(4).joinToString(" ")))
        assertEquals("errAadhaar", err("aadhaar", "1234 5678"))
        // Stricter than the web version: a wrong check digit, or a first digit of 0 or 1, is caught.
        val wrongCheck = good.dropLast(1) + ((good.last() - '0' + 1) % 10)
        assertEquals("errAadhaarCheck", err("aadhaar", wrongCheck))
        assertEquals("errAadhaarCheck", err("aadhaar", "1234 5678 9012"))
        assertEquals("560001", ok("pincode", "560 001"))
        assertEquals("errPincode", err("pincode", "5600"))
        assertEquals("errPincode", err("pincode", "060001")) // no Indian PIN starts with 0
    }

    @Test fun `verhoeff known values`() {
        assertTrue(verhoeffValid("2363"))
        assertFalse(verhoeffValid("2364"))
        assertEquals(3, verhoeffCheckDigit("236"))
    }

    @Test fun `PAN check`() {
        assertEquals("ABCPE1234F", ok("pan", "a b c p e one two three four f"))
        assertEquals("errPan", err("pan", "ABCDE1234F")) // 4th letter must be a holder type
        assertEquals("errPan", err("pan", "ABCP1234F"))
    }

    @Test fun `numbers and amounts`() {
        assertEquals("5000", ok("number", "5,000"))
        assertEquals("5000", ok("number", "5 thousand"))
        assertEquals("200000", ok("number", "2 lakh"))
        assertEquals("200000", ok("number", "दो लाख"))
        assertEquals("errNumber", err("number", "no idea"))
    }

    @Test fun `names are capitalised and cleaned`() {
        assertEquals("RAMESH KUMAR", ok("name", "ramesh kumar"))
        assertEquals("SITA DEVI", ok("name", "sita 123 devi"))
        assertEquals("रमेश कुमार", ok("name", "रमेश कुमार"))
        assertEquals("errName", err("name", "12"))
    }

    @Test fun `choices match English, Hindi and synonyms`() {
        val f = field("choice", options = listOf(
            Option("Male", "पुरुष", listOf("male", "man")),
            Option("Female", "महिला", listOf("female", "woman")),
        ))
        fun pick(s: String) = validateAnswer(f, s, now)
        assertEquals(Checked.Ok("Female"), pick("I am a woman"))
        assertEquals(Checked.Ok("Female"), pick("महिला"))
        assertEquals(Checked.Ok("Male"), pick("male"))
        assertEquals(Checked.Ok("Female"), pick("2"))
        assertEquals(Checked.Bad("errChoice"), pick("banana"))
        assertEquals("महिला", localValue(f, "Female", Lang.HI))
    }

    @Test fun `email and IFSC parsing`() {
        assertEquals("ramesh@gmail.com", ok("email", "ramesh at gmail dot com"))
        assertEquals("ramesh.k@gmail.com", ok("email", "Ramesh.K@Gmail.com"))
        assertEquals("errEmail", err("email", "not an email"))
        assertEquals("SBIN0001234", ok("ifsc", "S B I N zero zero zero one two three four"))
        assertEquals("SBIN0001234", ok("ifsc", "sbin0001234"))
        assertEquals("errIfsc", err("ifsc", "SBIN1001234"))
        assertEquals("errIfsc", err("ifsc", "SBIN000"))
    }

    @Test fun `display adds spaces to long numbers`() {
        assertEquals("2341 2341 2341", displayValue(field("aadhaar"), "234123412341"))
        assertEquals("98765 43210", displayValue(field("phone"), "9876543210"))
        assertEquals("9, 8, 7", speakableDigits("987"))
    }

    @Test fun `numbers are masked before any model sees them`() {
        assertEquals("my number is [number] ok", maskNumbers("my number is 9876543210 ok"))
        assertEquals("it is [number]", maskNumbers("it is nine eight seven six five"))
        assertEquals("आधार [number] है", maskNumbers("आधार २३४१ २३४१ २३४१ है"))
        assertEquals("call [number].", maskNumbers("call 98765-43210."))
        assertEquals("([number]).", maskNumbers("(98765 43210)."))
        assertEquals("[number] please", maskNumbers("double five three two please"))
        assertEquals("नंबर [number] है", maskNumbers("नंबर नौ आठ दो पाँच है"))
        // short numbers and ordinary words stay: an age, a house number, "do" in Hinglish
        assertEquals("I am 76 years old", maskNumbers("I am 76 years old"))
        assertEquals("do din pehle", maskNumbers("do din pehle"))
        assertEquals("house 12, lane 4", maskNumbers("house 12, lane 4"))
    }

    @Test fun `voice commands in English and Hindi`() {
        assertEquals(Command.REPEAT, parseCommand("Repeat."))
        assertEquals(Command.REPEAT, parseCommand("दोबारा"))
        assertEquals(Command.SKIP, parseCommand("skip"))
        assertEquals(Command.SKIP, parseCommand("छोड़ो"))
        assertEquals(Command.BACK, parseCommand("Go back"))
        assertEquals(Command.YES, parseCommand("हाँ"))
        assertEquals(Command.NO, parseCommand("नहीं"))
        assertNull(parseCommand("Ramesh Kumar"))
        assertEquals(Command.LATER, parseCommand("I don't know"))
        assertEquals(Command.LATER, parseCommand("I do not have it."))
        assertEquals(Command.LATER, parseCommand("पता नहीं"))
        assertEquals(Command.HELP, parseCommand("Where do I find this?"))
        assertEquals(Command.HELP, parseCommand("मदद"))
        assertEquals(Command.NO, parseCommand("no"))
    }

    @Test fun `every message has Hindi`() {
        for (k in Messages.KEYS) assertTrue("no Hindi for $k", Messages.hasHindi(k))
        assertEquals("I heard 9, 8. Is that correct? Say yes or no.", Messages.get("confirmSpeak", Lang.EN, "digits" to "9, 8"))
    }
}
