// What pages ask the window to do: open an item, play, go to a section, show a message or a choice.
// Main connects to these; pages never need to know about the window.
pragma Singleton
import QtQuick

QtObject {
    signal open(var item)
    signal play(var item, bool fromStart)
    signal goSection(string id)
    signal back()
    signal toast(string message)
    signal choose(string title, var options, var onChoose)
    signal focusRail()
    signal openList(string key, string title, string src)
    signal openPerson(var person, string src, string sectionId)
    signal openController()           // the controller diagram
    signal promptUpdate()             // asks whether to install the new version the updater found
    signal promptRestart()            // asks whether to restart into the version just installed
    signal watchStateChanged()        // something was played or marked: pages refresh progress and ticks
}
