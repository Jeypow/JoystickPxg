#Requires AutoHotkey v2.0
#SingleInstance Force
Persistent()

; =============================================================================
; JoystickPxg — Simulador de Teclado, Mouse e Macros para Controles (DualShock 3 e Universal)
; =============================================================================

#Include "src\utils\Json.ahk"
#Include "src\input\HidRawInput.ahk"
#Include "src\input\XInputEngine.ahk"
#Include "src\input\WinMMJoystick.ahk"
#Include "src\input\KeyboardSync.ahk"
#Include "src\core\ConfigManager.ahk"
#Include "src\core\UpdateManager.ahk"
#Include "src\core\ActionExecutor.ahk"
#Include "src\core\InputManager.ahk"
#Include "src\ui\ThemeHelper.ahk"
#Include "src\ui\DetectDialog.ahk"
#Include "src\ui\StepStyleDialog.ahk"
#Include "src\ui\StepOverridesDialog.ahk"
#Include "src\ui\ActionEditor.ahk"
#Include "src\ui\DeviceMonitor.ahk"
#Include "src\ui\GridOverlay.ahk"
#Include "src\ui\RotationWindow.ahk"
#Include "src\ui\RadialRingWindow.ahk"
#Include "src\ui\GroupAnchorWindow.ahk"
#Include "src\ui\WidgetPacksDialog.ahk"
#Include "src\ui\RotationManager.ahk"
#Include "src\lib\WebViewToo\WebViewToo.ahk"
#Include "src\ui\SidebarTree.ahk"
#Include "src\ui\InspectorPanel.ahk"
#Include "src\ui\MainWindow.ahk"
#Include "src\ui\WebMainWindow.ahk"

; Melhora resposta em segundo plano enquanto jogos estão rodando
try ProcessSetPriority("AboveNormal")

; Aplica e fixa o ícone oficial do JoystickPxg (janela, barra de tarefas e bandeja)
if FileExist(A_ScriptDir "\src\assets\app_icon.ico")
    try TraySetIcon(A_ScriptDir "\src\assets\app_icon.ico", 1, true)

global gConfig := ConfigManager(A_ScriptDir)
global gExecutor := ActionExecutor()
global gMainWin := ""
try {
    gMainWin := WebMainWindow(gConfig, gExecutor)
} catch {
    gMainWin := MainWindow(gConfig, gExecutor)
}
global gInputMgr := InputManager(gMainWin.gui.Hwnd, gConfig, gExecutor)

gMainWin.AttachInputManager(gInputMgr)
gInputMgr.Start()
gMainWin.Show()

OnExit((*) => AppCleanup())

; Atalho global: Ctrl+Alt+P pausa ou retoma o mapeamento a qualquer momento
^!p:: {
    global gMainWin
    gMainWin.ToggleActive()
}

AppCleanup() {
    global gInputMgr, gExecutor
    try {
        if (gInputMgr)
            gInputMgr.Stop()
        else if (gExecutor)
            gExecutor.ReleaseAll()
    }
}
