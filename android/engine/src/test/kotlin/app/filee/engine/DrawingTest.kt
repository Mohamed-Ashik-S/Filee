package app.filee.engine

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class DrawingTest {
    private val manipur = Library.byId("manipur-old-age-pension")
    private fun opsFor(id: String, value: String) = layoutAnswers(manipur, mapOf(id to value)).filter { it.fieldId == id }

    @Test fun `split text into cell rows`() {
        assertEquals(listOf("12 MG ROAD", "JAIPUR"), splitForCells("12 MG ROAD JAIPUR", 10))
        assertEquals(listOf("ABCDE", "FGH", "XY"), splitForCells("ABCDEFGH XY", 5))
    }

    @Test fun `tick boxes, cells and free text`() {
        assertEquals(listOf(DrawOp.Tick("gender", manipur.fields.first { it.id == "gender" }.optionBoxes.getValue("Female"))), opsFor("gender", "Female"))

        val dob = opsFor("dob", "15/03/1950").single() as DrawOp.Cells
        assertEquals("15031950", dob.text)
        assertEquals(8, dob.count)

        val name = opsFor("full_name", "RAMESH KUMAR").single()
        assertTrue(name is DrawOp.Fitted)

        // address goes row by row in the cells, and freely across the rows when it is too long
        val addr = opsFor("address", "12 MG Road Jaipur")
        assertEquals(listOf("12 MG ROAD", "JAIPUR"), addr.map { (it as DrawOp.Cells).text })
        val long = opsFor("address", "House 1234 Very Long Street Name Near The Old Temple Jaipur")
        assertTrue(long.single() is DrawOp.Fitted)

        // more digits than printed cells: still one per slot
        val acct = opsFor("bank_account", "123456789012345678").single() as DrawOp.Cells
        assertEquals(18, acct.count)
    }

    @Test fun `placeholders are erased first`() {
        val au = Library.byId("au-withdrawal-slip")
        val ops = layoutAnswers(au, mapOf("date" to "30/11/2026"))
        assertTrue(ops.first() is DrawOp.Erase)
    }
}
