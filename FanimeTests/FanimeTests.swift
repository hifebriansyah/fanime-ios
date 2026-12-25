import Foundation
import Testing
@testable import Fanime

private func read<T: Decodable>(_ type: T.Type, _ json: String) throws -> T { try JSONDecoder().decode(type, from: Data(json.utf8)) }

struct FanimeTests {
    @Test func listsMayBeMissing() throws {
        let lists = try read(Lists.self, #"{"myList":null,"today":[{"id":1,"idMal":0,"title":"A","studio":"","cover":"","status":"Unknown","episodes":0,"airedEpisodes":0,"downloadedEps":null}],"trending":[{"id":2,"title":"B","studio":"Shaft","status":"FINISHED","episodes":12,"downloadedEps":[1,2]}]}"#)
        #expect(lists.tabs.map(\.count) == [0, 1, 1])
        #expect(lists.tabs[1][0].line == "? eps")
        #expect(lists.tabs[2][0].line == "Shaft • FINISHED")
        #expect(lists.tabs[2][0].downloaded == 2)
    }

    @Test func episodesSayHowFarTheyAre() throws {
        let job = #""mediaId":1,"title":"A","provider":"auto""#
        let detail = try read(Detail.self, """
        {"anime":{"id":1,"title":"A"},"description":"","inList":true,"episodes":[
        {"number":1,"downloaded":true,"sizeBytes":205023262},
        {"number":2,"downloaded":false,"sizeBytes":0,"downloadJob":{\(job),"episode":2,"state":"downloading","downloadedBytes":10485760,"totalBytes":20971520,"speedBps":524288,"percent":50,"playable":true}},
        {"number":3,"downloaded":false,"sizeBytes":0,"downloadJob":{\(job),"episode":3,"state":"error","downloadedBytes":0,"totalBytes":0,"speedBps":0,"percent":0,"error":"no results"}},
        {"number":4,"downloaded":false,"sizeBytes":0,"downloadJob":{\(job),"episode":4,"state":"queued","downloadedBytes":0,"totalBytes":0,"speedBps":0,"percent":0}},
        {"number":5,"downloaded":false,"sizeBytes":0}]}
        """)
        #expect(detail.all.map(\.status.text) == ["Downloaded • 195.5 MB", "50% • 10.0 MB / 20.0 MB • 512 KB/s • Tap to play", "Error: no results", "Queued", "Tap to download"])
        #expect(detail.all.map(\.playable) == [true, true, false, false, false])
        #expect(detail.all.first(where: \.early)?.number == 2)
        #expect(detail.missing == [3, 5]) // not the ones on their way
        #expect(detail.latest == [5])
    }

    @Test func descriptionsLoseTheirHtml() {
        #expect(plain("One &amp; <i>two</i>.\n<br><br>\nThree&#039;s<br />four &amp;lt;") == "One & two.\n\nThree's\nfour &lt;")
    }

    @Test func offersFollowTheWebPage() {
        let sections = [Section(name: "Intro", start: 28, end: 118), Section(name: "Outro", start: 1388, end: 1478)]
        func offer(_ time: Double, _ length: Double = 1500, next: Bool = true) -> Offer { Offer(at: time, of: length, sections, hasNext: next) }
        #expect(offer(10) == Offer(at: 0, of: 0, [], hasNext: false))
        #expect(offer(30).skip?.name == "Intro" && !offer(30).next)
        #expect(offer(117.5).skip == nil) // the last second is not worth a button
        #expect(offer(1400).skip != nil && offer(1400).next) // something comes after the ending
        #expect(offer(1400, 1480).skip == nil && offer(1400, 1480).next)
        #expect(offer(1400, 1480, next: false).skip != nil && !offer(1400, 1480, next: false).next)
    }

    @Test func skipTimesAreRead() throws {
        let times = try read(SkipTimes.self, #"{"found":true,"results":[{"episodeLength":1500,"interval":{"endTime":118.7,"startTime":28.7},"skipType":"op"},{"interval":{"endTime":5,"startTime":5},"skipType":"ed"},{"interval":{"endTime":9,"startTime":5},"skipType":"recap"}]}"#)
        #expect(times.sections == [Section(name: "Intro", start: 28.7, end: 118.7), Section(name: "RECAP", start: 5, end: 9)])
    }

    @Test func labels() {
        #expect([0, 65.9, 3725, .nan].map(timeLabel) == ["0:00", "1:05", "1:02:05", "0:00"])
        #expect(Playback.rates.map(rateLabel) == ["1x", "1.25x", "1.5x", "2x", "0.75x"])
        #expect([0, 2048, 3_145_728].map(speedLabel) == ["", "2 KB/s", "3.0 MB/s"])
    }

    @Test func addresses() {
        #expect(serverAddress(" MF-asus.local/ ") == "http://mf-asus.local:3002")
        #expect(serverAddress("https://a.example") == "https://a.example")
        #expect(serverAddress("a b") == nil && serverAddress("a:99999") == nil)
        let api = Api(base: "http://h:1")
        #expect(api.video(7, "Re:Zero + & ?", 3).absoluteString == "http://h:1/video/7/3?title=Re%3AZero%20%2B%20%26%20%3F")
        #expect(api.picture("/api/image?id=1&url=https%3A%2F%2Fx")?.absoluteString == "http://h:1/api/image?id=1&url=https%3A%2F%2Fx")
        #expect(api.picture("") == nil)
    }

    @Test func remoteCodes() {
        #expect(["fanime://remote/012345", " 012 345 ", "012-345"].map(Remote.code(in:)) == ["012345", "012345", "012345"])
        #expect(["12345", "https://a.example/123456", "fanime://remote/1234567"].allSatisfy { Remote.code(in: $0) == nil })
    }

    @Test func remoteOrders() throws {
        func json(_ command: RemoteCommand) throws -> String {
            let coder = JSONEncoder()
            coder.outputFormatting = .sortedKeys
            return String(decoding: try coder.encode(RemoteOrder(code: "1", command: command)), as: UTF8.self)
        }
        #expect(try json(.toggle) == #"{"code":"1","do":"toggle"}"#)
        #expect(try json(.jump(-10)) == #"{"code":"1","do":"jump","value":-10}"#)
        #expect(try json(.open(7, 3)) == #"{"code":"1","do":"open","ep":3,"id":7}"#)
    }

    @Test func remotePositionGoesOn() throws {
        let news = try read(RemoteNews.self, #"{"version":5,"online":true,"ageMs":2000,"state":{"id":7,"title":"A","ep":1,"playing":true,"time":10,"length":100,"rate":1.5}}"#)
        #expect(news.state?.position(after: 2) == 13)
        #expect(news.state?.position(after: 900) == 100)
        #expect(try read(RemoteNews.self, #"{"version":5,"online":false,"ageMs":0,"state":null}"#).state == nil)
    }
}
