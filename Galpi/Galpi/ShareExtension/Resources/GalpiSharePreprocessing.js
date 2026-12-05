//
//  GalpiSharePreprocessing.js
//  GalpiShare
//
//  Created by euijjang97 on 12/5/26.
//
//  Safari 공유 때 렌더된 페이지에서 요약 근거를 뽑는다.
//  스크립트로 그리는 페이지는 원문 HTML 을 다시 받아도 본문이 비어 있어,
//  사용자가 보고 있던 화면의 글을 그대로 넘긴다. 키는 ShareViewController 의 PreprocessingKey 와 같다.

var GalpiSharePreprocessing = function() {};

GalpiSharePreprocessing.prototype = {
    run: function(parameters) {
        function metaContent(selector) {
            var element = document.querySelector(selector);
            return element ? (element.getAttribute("content") || "") : "";
        }

        // 네이버 블로그 PC 화면은 본문이 같은 출처 iframe(#mainFrame) 안에 있다.
        var root = document;
        try {
            var frame = document.querySelector("iframe#mainFrame");
            if (frame && frame.contentDocument && frame.contentDocument.body) {
                root = frame.contentDocument;
            }
        } catch (error) {}

        var container = root.querySelector("article") || root.querySelector("main") || root.body;
        var text = container ? (container.innerText || "") : "";

        parameters.completionFunction({
            url: document.URL,
            title: metaContent("meta[property='og:title']") || document.title || "",
            description: metaContent("meta[property='og:description']")
                || metaContent("meta[name='description']") || "",
            body: text.replace(/\s+/g, " ").trim().slice(0, 8000)
        });
    },

    finalize: function(parameters) {}
};

var ExtensionPreprocessingJS = new GalpiSharePreprocessing;
