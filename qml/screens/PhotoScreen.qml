// A photo full screen. Left/Right go through the album, A starts or stops a slideshow, B goes back.
import QtQuick

FocusScope {
    id: root
    property var item: ({})
    property var photos: [item]
    property int index: 0
    property bool slideshow: false
    readonly property var current: photos[index] || item

    function load() {
        if (!item.parentRatingKey) return;
        Api.get("", "/library/metadata/" + item.parentRatingKey + "/children", {}, function (d) {
            var list = Api.items(d).filter(p => p.type === "photo");
            if (!list.length) return;
            root.photos = list;
            root.index = Math.max(0, list.findIndex(p => p.ratingKey === item.ratingKey));
        });
    }
    Component.onCompleted: load()
    Binding { target: screensaver; property: "inhibited"; value: root.slideshow && root.visible }

    Keys.onLeftPressed: index = (index - 1 + photos.length) % photos.length
    Keys.onRightPressed: index = (index + 1) % photos.length
    Keys.onReturnPressed: slideshow = !slideshow
    Timer { interval: 6000; repeat: true; running: root.slideshow && root.visible; onTriggered: root.index = (root.index + 1) % root.photos.length }

    Rectangle { anchors.fill: parent; color: "black" }
    Image {
        id: img
        anchors.fill: parent
        fillMode: Image.PreserveAspectFit
        asynchronous: true
        source: plex.imageUrl(root.current.Media && root.current.Media[0] && root.current.Media[0].Part ? root.current.Media[0].Part[0].key : (root.current.thumb || ""), 1920, 1080)
        opacity: status === Image.Ready ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 300 } }
    }
    Text {
        anchors { left: parent.left; bottom: parent.bottom; margins: Theme.margin }
        text: (root.current.title || "") + "   " + (root.index + 1) + " / " + root.photos.length + (root.slideshow ? "   " + qsTr("Slideshow") : "")
        font.family: Theme.font; font.pixelSize: Theme.sizeSmall; color: Theme.dim
        style: Text.Outline; styleColor: "black"
    }
}
