import Foundation
import Testing
@testable import KWh_Gas_Companion

struct EIAGasolinePriceTests {

    // Trimmed copy of the EIA page layout: gasoline table first, diesel table (same row names, different numbers) after.
    private let page = """
    <html><body><h2>U.S. Regular Gasoline Prices*(dollars per gallon)</h2>
    <table><tr><th></th><th>Change from</th></tr>
    <tr><th></th><th>11/02/26</th><th>11/09/26</th><th>11/16/26</th><th>2 year ago</th></tr>
    <tr><td>U.S.</td><td>4.153</td><td>3.995</td><td>3.805</td><td>0.759</td></tr>
    <tr><td>East Coast<br>(PADD1)</td><td>3.936</td><td>3.847</td><td>3.707</td></tr>
    <tr><td>Central Atlantic<br>(PADD1B)</td><td>4.232</td><td>4.146</td><td>4.064</td></tr>
    <tr><td>Midwest<br>(PADD2)</td><td>4.102</td><td>3.868</td><td>3.604</td></tr>
    <tr><td>Rocky Mountain<br>(PADD4)</td><td>4.213</td><td>3.946</td><td>3.696</td></tr>
    <tr><td>West Coast<br>(PADD5)</td><td>5.296</td><td>5.110</td><td>4.933</td></tr>
    <tr><td>West Coast<br>less California</td><td>4.771</td><td>4.584</td><td>4.405</td></tr>
    <tr><th>States</th></tr>
    <tr><td>California</td><td>5.748</td><td>5.562</td><td>5.387</td></tr>
    <tr><td>Texas</td><td>3.578</td><td>3.408</td><td>3.216</td></tr>
    </table>
    <h2>U.S. On-Highway Diesel Fuel Prices*(dollars per gallon)</h2>
    <table><tr><td>U.S.</td><td>9.111</td><td>9.222</td><td>9.333</td></tr>
    <tr><td>California</td><td>8.111</td><td>8.222</td><td>8.333</td></tr></table>
    </body></html>
    """

    @Test func stateWithItsOwnRowUsesTheLatestWeek() {
        let quote = EIAGasolinePrice.parse(html: page, stateAbbrev: "tx")
        #expect(quote?.usdPerGallon == 3.216)
        #expect(quote?.label == "Texas")
        #expect(quote?.isStateLevel == true)
        #expect(quote?.asOf == "11/16/26")
    }

    @Test func californiaIsNotConfusedWithTheLessCaliforniaRowOrDiesel() {
        #expect(EIAGasolinePrice.parse(html: page, stateAbbrev: "CA")?.usdPerGallon == 5.387)
    }

    @Test func otherStatesFallBackToTheirPaddRegion() {
        let wyoming = EIAGasolinePrice.parse(html: page, stateAbbrev: "WY")   // PADD4
        #expect(wyoming?.usdPerGallon == 3.696)
        #expect(wyoming?.label == "Rocky Mountain (PADD 4)")
        #expect(wyoming?.isStateLevel == false)

        #expect(EIAGasolinePrice.parse(html: page, stateAbbrev: "NJ")?.label == "Central Atlantic (PADD 1B)")
        #expect(EIAGasolinePrice.parse(html: page, stateAbbrev: "OR")?.usdPerGallon == 4.933)   // PADD5, not "less California"
    }

    @Test func missingRegionRowFallsBackToUSAverageNotDiesel() {
        let quote = EIAGasolinePrice.parse(html: page, stateAbbrev: "GA")   // PADD1C row absent from the fixture
        #expect(quote?.usdPerGallon == 3.805)
        #expect(quote?.label == "U.S. average")
    }

    @Test func unrelatedPageReturnsNil() {
        #expect(EIAGasolinePrice.parse(html: "<html>no table here</html>", stateAbbrev: "TX") == nil)
    }
}
