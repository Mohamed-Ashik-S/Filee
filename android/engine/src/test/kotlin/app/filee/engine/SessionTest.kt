package app.filee.engine

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate

class SessionTest {
    private val now = LocalDate.of(2026, 11, 30)
    private fun session(id: String) = Session(Library.byId(id)) { now }
    private fun Session.askingFor() = (current.prompt as? Session.Prompt.Ask)?.field?.id

    @Test fun `guided flow fills the withdrawal slip, numbers need a yes`() {
        val s = session("au-withdrawal-slip")
        val asked = mutableListOf<String>()
        // Answer each question in turn; numbers are read back and need a yes.
        val answers = mapOf(
            "full_name" to "ramesh kumar", "bank_account" to "one two three four five six", "branch" to "jaipur",
            "amount" to "5 thousand", "mobile" to "98765 43210",
        )
        var guard = 0
        while (s.current.prompt is Session.Prompt.Ask && guard++ < 20) {
            val f = (s.current.prompt as Session.Prompt.Ask).field
            asked += f.id
            val t = s.handle(answers[f.id] ?: "test")
            if (t.prompt is Session.Prompt.Confirm) {
                assertTrue("${f.id} should be a number type", f.type in CONFIRM_TYPES)
                s.handle("haan")
            }
        }
        assertEquals(Session.Prompt.Review, s.current.prompt)
        assertFalse("derived fields are never asked", asked.contains("amount_words") || asked.contains("date"))

        val v = s.values()
        assertEquals("123456", v["bank_account"])
        assertEquals("5000", v["amount"])
        assertEquals("FIVE THOUSAND RUPEES", v["amount_words"])
        assertEquals("30/11/2026", v["date"])
    }

    @Test fun `saying no to the read-back asks again, a new number is read back again`() {
        val s = session("old-age-pension")
        while (s.askingFor() != "mobile") s.handle("skip")
        val t = s.handle("98765 43210")
        assertEquals("9876543210", (t.prompt as Session.Prompt.Confirm).value)
        assertNull("not kept before the yes", s.values()["mobile"])
        val no = s.handle("नहीं")
        assertEquals("mobile", s.askingFor())
        assertEquals("sayAgain", no.notice)
        s.handle("98765 00000")
        val again = s.handle("99999 11111") // said a new number instead of yes / no
        assertEquals("9999911111", (again.prompt as Session.Prompt.Confirm).value)
        s.handle("yes")
        assertEquals("9999911111", s.values()["mobile"])
    }

    @Test fun `bad answers are not kept`() {
        val s = session("old-age-pension")
        while (s.askingFor() != "dob") s.handle("skip")
        val t = s.handle("1 January 2030")
        assertEquals("errFuture", t.notice)
        assertEquals("dob", s.askingFor())
        assertNull(s.values()["dob"])
    }

    @Test fun `commands repeat, help, later, back`() {
        val s = session("old-age-pension")
        assertEquals("full_name", s.askingFor())
        assertEquals("full_name", (s.handle("repeat").prompt as Session.Prompt.Ask).field.id)
        s.handle("ramesh")
        assertEquals("father_name", s.askingFor())
        s.handle("go back")
        assertEquals("full_name", s.askingFor())
        while (s.askingFor() != "aadhaar") s.handle("skip")
        assertEquals("help", s.handle("where do I find this").notice)
        val later = s.handle("pata nahi")
        assertEquals("laterNoted", later.notice)
        assertTrue(s.laterFields().any { it.id == "aadhaar" })
    }

    @Test fun `nothing is final without a yes at the review`() {
        val s = session("manipur-old-age-pension")
        while (s.current.prompt is Session.Prompt.Ask) s.handle("skip")
        assertEquals(Session.Prompt.Review, s.current.prompt)
        assertEquals("reviewNeedAny", s.handle("yes").notice) // nothing answered yet
        assertFalse(s.isFinished)
        assertTrue(runCatching { s.finalValues() }.isFailure)

        // change the date of birth from the review, then come straight back to it
        assertEquals("dob", (s.handle("change date of birth").prompt as Session.Prompt.Ask).field.id)
        s.handle("15 March 1950")
        assertEquals(Session.Prompt.Review, s.current.prompt)
        assertEquals("76", s.values()["age"])

        // "change age" goes to the answer the age comes from
        assertEquals("dob", (s.edit("age").prompt as Session.Prompt.Ask).field.id)
        s.handle("15 December 1950")
        assertEquals("75", s.values()["age"])

        assertEquals("reviewNoMatch", s.handle("banana").notice)
        assertEquals(Session.Prompt.Finished, s.handle("सब सही").prompt)
        assertTrue(s.isFinished)
        assertEquals("15/12/1950", s.finalValues()["dob"])
    }
}
