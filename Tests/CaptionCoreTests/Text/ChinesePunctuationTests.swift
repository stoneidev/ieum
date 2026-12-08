import Testing

@testable import CaptionCore

@Suite("Chinese final punctuation")
struct ChinesePunctuationTests {
    @Test func aSentenceWithoutAnEndMarkGetsAFullStop() {
        // Finals measured on the gap sample (Benchmarks/research, gaps-zh-CN).
        #expect(ChinesePunctuation.finalized("新产品的销量比预期要好", language: "zh") == "新产品的销量比预期要好。")
        #expect(ChinesePunctuation.finalized("最后我们来确定下次会议的时间", language: "zh") == "最后我们来确定下次会议的时间。")
    }

    @Test func existingEndMarksAreKept() {
        #expect(ChinesePunctuation.finalized("首先我来介绍一下上个月的销售情况。", language: "zh") == "首先我来介绍一下上个月的销售情况。")
        #expect(ChinesePunctuation.finalized("你们准备好了吗？", language: "zh") == "你们准备好了吗？")
        #expect(ChinesePunctuation.finalized("太好了！", language: "zh") == "太好了！")
        #expect(ChinesePunctuation.finalized("可以吗 OK?", language: "zh") == "可以吗 OK?")
        #expect(ChinesePunctuation.finalized("然后……", language: "zh") == "然后……")
    }

    @Test func theFullStopGoesInsideClosingQuotes() {
        #expect(ChinesePunctuation.finalized("他说“好的”", language: "zh") == "他说“好的。”")
        #expect(ChinesePunctuation.finalized("他说“好的。”", language: "zh") == "他说“好的。”")
    }

    @Test func aTrailingCommaBecomesAFullStop() {
        #expect(ChinesePunctuation.finalized("我们先看一下数据，", language: "zh") == "我们先看一下数据。")
        #expect(ChinesePunctuation.finalized("预算、", language: "zh") == "预算。")
    }

    @Test func spacesNextToFullWidthPunctuationAreRemoved() {
        #expect(ChinesePunctuation.finalized("如果有问题 ，请随时提出。", language: "zh") == "如果有问题，请随时提出。")
        #expect(ChinesePunctuation.finalized("产品路线图 ，请打开共享的电子表格。 请各个团队汇报进度。", language: "zh")
            == "产品路线图，请打开共享的电子表格。请各个团队汇报进度。")
    }

    @Test func latinWordsKeepTheirSpaces() {
        #expect(ChinesePunctuation.finalized("我们用 Kubernetes 部署", language: "zh") == "我们用 Kubernetes 部署。")
    }

    @Test func otherLanguagesAndEmptyTextAreUntouched() {
        #expect(ChinesePunctuation.finalized("", language: "zh") == "")
        #expect(ChinesePunctuation.finalized("Let us begin", language: "en") == "Let us begin")
        #expect(ChinesePunctuation.finalized("회의를 시작하겠습니다", language: "ko") == "회의를 시작하겠습니다")
        #expect(ChinesePunctuation.finalized("会議を始めます 、", language: "ja") == "会議を始めます 、")
    }

    @Test func statistics() {
        #expect(ChinesePunctuation.endsSentence("好的。"))
        #expect(ChinesePunctuation.endsSentence("他说“好的。”"))
        #expect(!ChinesePunctuation.endsSentence("新产品的销量比预期要好"))
        #expect(!ChinesePunctuation.endsSentence(""))
        #expect(ChinesePunctuation.straySpaces("路线图 ，请打开。 请") == 2)
        #expect(ChinesePunctuation.straySpaces("我们用 Kubernetes 部署") == 0)
    }
}
