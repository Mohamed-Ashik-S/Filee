package app.filee.engine

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/** Reads the real skill files in public/forms, the ones the web version uses. */
object Library {
    private val dir = File(System.getProperty("filee.forms") ?: "../../public/forms")
    val forms: List<FormSkill> by lazy { Skills.LIBRARY_IDS.map { load(it) } }
    fun load(id: String): FormSkill = Skills.parse(File(dir, "$id.json").readText())
    fun byId(id: String) = forms.first { it.id == id }
}

class SkillTest {
    @Test fun `every library skill loads and passes the checks`() {
        for (form in Library.forms) {
            assertEquals("${form.id}: ${Skills.problems(form)}", emptyList<String>(), Skills.problems(form))
            assertTrue("${form.id} has no keep-ready list", form.bring.size >= 2)
        }
    }

    @Test fun `skill extras are read`() {
        val manipur = Library.byId("manipur-old-age-pension")
        val age = manipur.fields.first { it.id == "age" }
        assertEquals("age", age.derive?.kind)
        assertEquals("dob", age.derive?.from)
        assertEquals(12, manipur.fields.first { it.id == "aadhaar" }.cells)
        assertEquals(2, manipur.fields.first { it.id == "address" }.rows.size)
        assertTrue(manipur.fields.first { it.id == "gender" }.optionBoxes.containsKey("Female"))
        assertTrue(manipur.fields.first { it.id == "ifsc" }.helpOpen)
        assertTrue(manipur.askable.none { it.id == "age" })

        val au = Library.byId("au-withdrawal-slip")
        assertEquals(listOf("sign"), au.handSteps.map { it.id })
        val words = au.fields.first { it.id == "amount_words" }.derive!!
        assertTrue(words.bare && words.rupees)
        assertEquals(false, au.badges)
    }

    @Test fun `skill checks catch bad boxes and duplicates`() {
        val good = Library.byId("old-age-pension")
        val bad = good.copy(fields = good.fields + good.fields[0].copy(box = Box(0.9, 0.9, 0.2, 0.2)))
        val p = Skills.problems(bad)
        assertTrue(p.toString(), p.any { it.startsWith("duplicate id") })
        assertTrue(p.toString(), p.any { it.startsWith("box out of range") })
    }

    @Test fun `form library keyword matching`() {
        val lib = Library.forms
        assertEquals("manipur-old-age-pension", matchForm(lib, "I need a pension form")?.id)
        assertEquals("bank-account", matchForm(lib, "open a bank account")?.id)
        assertEquals("manipur-old-age-pension", matchForm(lib, "वृद्धावस्था पेंशन")?.id)
        assertEquals("au-withdrawal-slip", matchForm(lib, "I want to withdraw money")?.id)
        assertEquals("au-withdrawal-slip", matchForm(lib, "पैसे निकालना")?.id)
        assertNull(matchForm(lib, "passport"))
    }

    @Test fun `change requests find the right field`() {
        val bank = Library.byId("bank-account")
        assertEquals("address", bank.fields[findFieldByText(bank.fields, "change address")].id)
        assertEquals("father_name", bank.fields[findFieldByText(bank.fields, "change father name")].id)
        assertEquals("aadhaar", bank.fields[findFieldByText(bank.fields, "edit 6")].id)
        assertEquals(-1, findFieldByText(bank.fields, "change the weather"))

        val au = Library.byId("au-withdrawal-slip")
        fun which(t: String) = findFieldByText(au.fields, t).let { if (it >= 0) au.fields[it].id else null }
        assertEquals("bank_account", which("खाता नंबर बदलो"))
        assertEquals("full_name", which("खाताधारक का नाम बदलो"))
        assertEquals("full_name", which("नाम बदलो"))
        assertEquals("branch", which("शाखा बदलो"))
        assertEquals("amount", which("राशि बदलो"))
        assertEquals("bank_account", which("change account number"))
        assertEquals("branch", which("shaakha badlo"))
        assertEquals("bank_account", which("khata number badlo"))
        assertEquals("full_name", which("naam badlo"))
        assertEquals("amount", which("rashi badlo"))
        assertTrue(isChangeRequest("shaakha badlo"))
    }
}
