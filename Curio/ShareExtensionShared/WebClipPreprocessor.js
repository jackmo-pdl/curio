var CurioWebClipPreprocessor = function() {};

CurioWebClipPreprocessor.prototype = {
    run: function(arguments) {
        var selection = "";
        try {
            if (window.getSelection) {
                selection = String(window.getSelection().toString() || "").trim();
            }
        } catch (e) {}

        function metaContent(selector) {
            try {
                var el = document.querySelector(selector);
                return (el && el.content) ? String(el.content).trim() : "";
            } catch (e) {
                return "";
            }
        }

        var canonicalHref = "";
        try {
            var canon = document.querySelector('link[rel="canonical"]');
            if (canon && canon.href) {
                canonicalHref = String(canon.href).trim();
            }
        } catch (e) {}

        var pageURL = canonicalHref || (window.location ? String(window.location.href || "") : "");
        var pageTitle = metaContent('meta[property="og:title"], meta[name="twitter:title"]') || String(document.title || "").trim();
        var siteName = metaContent('meta[property="og:site_name"]') || (window.location ? String(window.location.hostname || "").replace(/^www\./i, "") : "");
        var rawImage = metaContent('meta[property="og:image"], meta[property="og:image:secure_url"], meta[name="twitter:image"]');
        var resolvedImage = "";
        if (rawImage) {
            try {
                resolvedImage = new URL(rawImage, pageURL || document.baseURI).href;
            } catch (e) {
                resolvedImage = rawImage;
            }
        }

        arguments.completionFunction({
            "title": pageTitle.slice(0, 500),
            "url": pageURL.slice(0, 2048),
            "siteName": siteName.slice(0, 200),
            "selectedText": selection.slice(0, 8000),
            "imageURL": resolvedImage.slice(0, 2048)
        });
    },
    finalize: function(arguments) {}
};

var ExtensionPreprocessingJS = new CurioWebClipPreprocessor();
