import XCTest

final class CarouselUITests: XCTestCase {
    @MainActor
    func launch(_ count: Int) -> XCUIApplication {
        let app = XCUIApplication(bundleIdentifier: "com.local.Seqra-iOS")
        app.launchEnvironment = ["SEQRA_QA_THEME": "ricePaper", "SEQRA_QA_ROUTE": "today", "SEQRA_QA_FOCUS_COUNT": String(count)]
        app.launch()
        XCTAssertTrue(app.staticTexts["今日重点"].waitForExistence(timeout: 10))
        return app
    }

    @MainActor
    func testFocusPagingAndTaskAccess() {
        let app = launch(3)
        let carousel = app.scrollViews["today.focus.carousel"]
        XCTAssertTrue(carousel.waitForExistence(timeout: 5))
        let page = app.descendants(matching: .any)["today.focus.page"].firstMatch
        XCTAssertTrue(page.waitForExistence(timeout: 5))
        XCTAssertEqual(page.value as? String, "第 1 项，共 3 项")
        let taskHeading = app.staticTexts["今日任务"]
        let taskY = taskHeading.frame.minY
        let height = carousel.frame.height
        XCTAssertLessThan(height, 380, "Three focus cards must occupy one row")
        XCTAssertTrue(taskHeading.isHittable)
        carousel.swipeLeft()
        XCTAssertTrue(NSPredicate(format: "value == %@", "第 2 项，共 3 项").evaluate(with: page) || waitValue(page, "第 2 项，共 3 项"))
        XCTAssertEqual(taskHeading.frame.minY, taskY, accuracy: 3, "Paging must not move ordinary tasks down")
        carousel.swipeLeft()
        XCTAssertTrue(waitValue(page, "第 3 项，共 3 项"))
        carousel.swipeRight()
        XCTAssertTrue(waitValue(page, "第 2 项，共 3 项"))
        carousel.swipeRight()
        XCTAssertTrue(waitValue(page, "第 1 项，共 3 项"))
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = "three-focus-cards"; shot.lifetime = .keepAlways; add(shot)
        carousel.buttons["重点操作"].firstMatch.tap()
        app.buttons["移出今日"].tap()
        XCTAssertTrue(waitValue(page, "第 1 项，共 2 项"))
        // A vertical drag starting in the carousel must reach the ordinary list.
        let start = carousel.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
        let end = carousel.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: -0.2))
        start.press(forDuration: 0.05, thenDragTo: end)
        XCTAssertLessThan(taskHeading.frame.minY, taskY - 40)
        let ordinary = app.staticTexts["准备周一的沟通提纲"].firstMatch
        if !ordinary.isHittable { app.swipeUp() }
        XCTAssertTrue(ordinary.isHittable)
        ordinary.tap()
        XCTAssertTrue(app.staticTexts["任务详情"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testSingleAndEmptyFocus() {
        var app = launch(1)
        XCTAssertTrue(app.scrollViews["today.focus.carousel"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["today.focus.page"].firstMatch.exists)
        XCTAssertTrue(app.staticTexts["今日任务"].isHittable)
        app.terminate()
        app = launch(0)
        XCTAssertTrue(app.buttons["选择今日重点"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.scrollViews["today.focus.carousel"].exists)
        XCTAssertTrue(app.staticTexts["今日任务"].isHittable)
    }

    @MainActor
    func testChineseDateAndTabs() {
        let app = launch(3)
        let date = app.staticTexts["today.date.label"]
        XCTAssertTrue(date.waitForExistence(timeout: 5))
        let original = date.label
        XCTAssertTrue(original.contains("九月二十六"))
        XCTAssertTrue(original.contains("周六"))
        XCTAssertTrue(original.contains("农历八月十六"))
        XCTAssertNil(original.rangeOfCharacter(from: .decimalDigits))
        XCTAssertLessThan(date.frame.height, 24, "Date must stay on one line")
        app.buttons["前一天"].tap()
        XCTAssertTrue(date.label.contains("九月二十五"))
        app.buttons["后一天"].tap()
        XCTAssertEqual(date.label, original)
        app.buttons["后一天"].tap()
        XCTAssertTrue(date.label.contains("九月二十七"))
        app.buttons["前一天"].tap()
        for name in ["周期", "任务", "空间", "我的", "今日"] {
            let tab = app.buttons[name].firstMatch
            XCTAssertTrue(tab.isHittable)
            tab.tap()
            XCTAssertTrue(tab.isSelected)
        }
        XCTAssertTrue(date.waitForExistence(timeout: 5))
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "chinese-date-frosted-tabs"; shot.lifetime = .keepAlways; add(shot)
    }

    @MainActor
    func routed(_ route: String) -> XCUIApplication {
        let app = XCUIApplication(bundleIdentifier: "com.local.Seqra-iOS")
        app.launchEnvironment = ["SEQRA_QA_THEME": "ricePaper", "SEQRA_QA_ROUTE": route, "SEQRA_QA_FOCUS_COUNT": "3", "SEQRA_QA_PAGES": "1"]
        app.launch()
        return app
    }

    @MainActor
    func testUnifiedNavigationAndEditing() {
        var app = routed("detail")
        XCTAssertTrue(app.buttons["关闭"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["任务详情"].isHittable)
        app.buttons["关闭"].tap()
        XCTAssertTrue(app.staticTexts["今日重点"].waitForExistence(timeout: 5))
        app.terminate()
        app = routed("edit")
        XCTAssertTrue(app.buttons["取消"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["编辑任务"].isHittable)
        let save = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "保存")).firstMatch
        XCTAssertTrue(save.isHittable)
        save.tap()
        XCTAssertTrue(app.staticTexts["今日重点"].waitForExistence(timeout: 5))
        app.terminate()
        app = routed("data")
        XCTAssertTrue(app.buttons["返回"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["数据"].firstMatch.isHittable)
        XCTAssertTrue(app.staticTexts["状态分布"].firstMatch.isHittable)
        app.buttons["返回"].tap()
        XCTAssertTrue(app.buttons["今日"].waitForExistence(timeout: 5))
        app.terminate()
        app = routed("space-list")
        XCTAssertTrue(app.staticTexts["秋日计划"].firstMatch.waitForExistence(timeout: 10))
        let canvas = app.buttons["画布"].firstMatch
        XCTAssertTrue(canvas.isHittable); canvas.tap()
        XCTAssertTrue(app.staticTexts["设计与交付"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["列表"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["确认下周的设计方案"].firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor
    func testLowerSectionsAndReport() {
        func capture(_ app: XCUIApplication, _ name: String) {
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = name; shot.lifetime = .keepAlways; add(shot)
        }
        var app = routed("mine")
        XCTAssertTrue(app.staticTexts["我的"].firstMatch.waitForExistence(timeout: 10))
        app.swipeUp(); app.swipeUp()
        capture(app, "17-appearance-settings")
        app.terminate()
        app = routed("data")
        XCTAssertTrue(app.staticTexts["状态分布"].waitForExistence(timeout: 10))
        app.swipeUp()
        let generate = app.buttons.matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "生成", "汇报")).firstMatch
        if !generate.isHittable { app.swipeUp() }
        XCTAssertTrue(generate.isHittable); generate.tap()
        XCTAssertTrue(app.buttons["复制"].waitForExistence(timeout: 5))
        app.swipeUp()
        capture(app, "18-generated-report")
        app.terminate()
        app = routed("detail")
        XCTAssertTrue(app.staticTexts["任务详情"].waitForExistence(timeout: 10))
        app.swipeUp()
        capture(app, "19-task-steps")
    }

    func waitValue(_ element: XCUIElement, _ value: String) -> Bool {
        XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", value), object: element)], timeout: 4) == .completed
    }
}
