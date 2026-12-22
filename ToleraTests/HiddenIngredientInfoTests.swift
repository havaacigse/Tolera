import Testing
@testable import Tolera

struct HiddenIngredientInfoTests {
    @Test("\"buğday unu, maltodekstrin\" malt tanımını göstermemeli")
    func maltodekstrinDoesNotShowMaltInfo() {
        let result = HiddenIngredientInfo.match(in: "buğday unu, maltodekstrin", allergen: .gluten)
        #expect(result == nil)
    }

    @Test("\"şeker, maltitol\" malt tanımını göstermemeli")
    func maltitolDoesNotShowMaltInfo() {
        let result = HiddenIngredientInfo.match(in: "şeker, maltitol", allergen: .gluten)
        #expect(result == nil)
    }

    @Test("\"glikoz şurubu, maltoz\" malt tanımını göstermemeli")
    func maltozDoesNotShowMaltInfo() {
        let result = HiddenIngredientInfo.match(in: "glikoz şurubu, maltoz", allergen: .gluten)
        #expect(result == nil)
    }

    @Test("\"maltodextrin\" (İngilizce yazım) malt tanımını göstermemeli")
    func maltodextrinEnglishSpellingDoesNotShowMaltInfo() {
        let result = HiddenIngredientInfo.match(in: "wheat flour, maltodextrin", allergen: .gluten)
        #expect(result == nil)
    }

    @Test("\"arpa maltı\" doğru tanımı göstermeye devam etmeli")
    func barleyMaltStillShowsCorrectInfo() {
        let result = HiddenIngredientInfo.match(in: "buğday unu, arpa maltı", allergen: .gluten)
        #expect(result?.phrase == "arpa maltı")
        #expect(result?.sentence == "arpa gluten içeren bir tahıldır")
    }

    @Test("yalın \"malt\" doğru tanımı göstermeye devam etmeli")
    func bareMaltStillShowsCorrectInfo() {
        let result = HiddenIngredientInfo.match(in: "şeker, malt", allergen: .gluten)
        #expect(result?.phrase == "malt")
        #expect(result?.sentence == "genellikle arpadan elde edilir")
    }

    @Test("\"maltodekstrin, malt özütü\" metninde malt tanımı yine çıkmalı")
    func maltodekstrinWithSeparateMaltExtractStillShowsMaltInfo() {
        let result = HiddenIngredientInfo.match(in: "maltodekstrin, malt özütü", allergen: .gluten)
        #expect(result?.phrase == "malt")
        #expect(result?.sentence == "genellikle arpadan elde edilir")
    }

    @Test("\"çavdar maltı\" yeni kaydı doğru tanımı göstermeli")
    func ryeMaltShowsCorrectInfo() {
        let result = HiddenIngredientInfo.match(in: "çavdar maltı, su", allergen: .gluten)
        #expect(result?.phrase == "çavdar maltı")
        #expect(result?.sentence == "çavdardan yapılır, çavdar gluten içeren bir tahıldır")
    }
}
