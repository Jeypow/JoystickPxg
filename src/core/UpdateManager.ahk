#Requires AutoHotkey v2.0

/**
 * Gerenciador de verificação e aplicação segura de atualizações do JoystickPxg.
 *
 * Princípio de integridade:
 * - Atualiza exclusivamente o motor do programa (JoystickPxg.ahk, src/, version.json,
 *   documentação e scripts auxiliares).
 * - NUNCA sobrescreve nem apaga dados do usuário: profiles/, assets/ e settings.json.
 */
class UpdateManager {
    static FALLBACK_VERSION := "1.0.0"
    static REPO_OWNER := "Jeypow"
    static REPO_NAME := "JoystickPxg"
    static DEFAULT_CHANNEL := "teste"

    static ENGINE_FILES := ["JoystickPxg.ahk", "version.json", "LICENSE", "README.md", "README.pt-BR.md"]
    static ENGINE_DIRS := ["src", "installer", "scripts"]
    static ASSET_SCAFFOLD_DIRS := [
        "profiles",
        "assets\buttons\skills",
        "assets\buttons\items",
        "assets\buttons\teleports",
        "assets\buttons\custom",
        "assets\icons\groups",
        "assets\icons\widgets"
    ]

    baseDir := ""

    __New(baseDir := "") {
        this.baseDir := (baseDir != "") ? RTrim(baseDir, "\/") : RTrim(A_ScriptDir, "\/")
    }

    GetLocalManifest() {
        manifest := Map(
            "version", UpdateManager.FALLBACK_VERSION,
            "channel", UpdateManager.DEFAULT_CHANNEL,
            "manifestUrl", UpdateManager.BuildManifestUrl(UpdateManager.DEFAULT_CHANNEL),
            "downloadUrl", UpdateManager.BuildDownloadUrl(UpdateManager.DEFAULT_CHANNEL),
            "releaseUrl", "https://github.com/" UpdateManager.REPO_OWNER "/" UpdateManager.REPO_NAME "/releases",
            "notes", ""
        )
        verPath := this.baseDir "\version.json"
        if FileExist(verPath) {
            try {
                parsed := UpdateManager.ParseManifestJson(FileRead(verPath, "UTF-8"))
                if (parsed is Map) {
                    for k, v in parsed {
                        if (v != "")
                            manifest[k] := v
                    }
                    if (!parsed.Has("manifestUrl") || parsed["manifestUrl"] = "")
                        manifest["manifestUrl"] := UpdateManager.BuildManifestUrl(manifest["channel"])
                    if (!parsed.Has("downloadUrl") || parsed["downloadUrl"] = "")
                        manifest["downloadUrl"] := UpdateManager.BuildDownloadUrl(manifest["channel"])
                }
            }
        }
        return manifest
    }

    GetLocalVersion() {
        return UpdateManager.NormalizeVersion(this.GetLocalManifest().Get("version", UpdateManager.FALLBACK_VERSION))
    }

    GetManifestUrl(overrideUrl := "") {
        if (Trim(overrideUrl) != "")
            return Trim(overrideUrl)
        m := this.GetLocalManifest()
        url := Trim(String(m.Get("manifestUrl", "")))
        if (url != "")
            return url
        return UpdateManager.BuildManifestUrl(m.Get("channel", UpdateManager.DEFAULT_CHANNEL))
    }

    static BuildManifestUrl(channel := "teste") {
        ch := (Trim(channel) != "") ? Trim(channel) : UpdateManager.DEFAULT_CHANNEL
        return "https://raw.githubusercontent.com/" UpdateManager.REPO_OWNER "/" UpdateManager.REPO_NAME "/" ch "/version.json"
    }

    static BuildDownloadUrl(channel := "teste") {
        ch := (Trim(channel) != "") ? Trim(channel) : UpdateManager.DEFAULT_CHANNEL
        return "https://github.com/" UpdateManager.REPO_OWNER "/" UpdateManager.REPO_NAME "/archive/refs/heads/" ch ".zip"
    }

    static NormalizeVersion(ver) {
        s := Trim(String(ver))
        if (SubStr(s, 1, 1) = "v" || SubStr(s, 1, 1) = "V")
            s := SubStr(s, 2)
        return Trim(s)
    }

    /**
     * Compara duas versões semânticas (ex: "1.0.0" vs "1.2.0" ou "v1.0.1").
     * Retorna:
     *   -1 se localVer < remoteVer (há atualização disponível)
     *    0 se iguais
     *    1 se localVer > remoteVer
     */
    static CompareVersions(localVer, remoteVer) {
        a := UpdateManager._SplitVersion(localVer)
        b := UpdateManager._SplitVersion(remoteVer)
        maxLen := (a.nums.Length > b.nums.Length) ? a.nums.Length : b.nums.Length
        loop maxLen {
            va := (A_Index <= a.nums.Length) ? a.nums[A_Index] : 0
            vb := (A_Index <= b.nums.Length) ? b.nums[A_Index] : 0
            if (va < vb)
                return -1
            if (va > vb)
                return 1
        }
        ; Se números empatarem, versão pré-release (ex: 1.0.0-beta) < versão final (1.0.0)
        if (a.pre != "" && b.pre = "")
            return -1
        if (a.pre = "" && b.pre != "")
            return 1
        if (a.pre != b.pre)
            return StrCompare(a.pre, b.pre) < 0 ? -1 : 1
        return 0
    }

    static _SplitVersion(ver) {
        clean := UpdateManager.NormalizeVersion(ver)
        pre := ""
        dashPos := InStr(clean, "-")
        if (dashPos > 0) {
            pre := SubStr(clean, dashPos + 1)
            clean := SubStr(clean, 1, dashPos - 1)
        }
        nums := []
        for part in StrSplit(clean, ".") {
            digits := RegExReplace(part, "[^0-9]", "")
            nums.Push(digits != "" ? Integer(digits) : 0)
        }
        if (nums.Length = 0)
            nums.Push(0)
        return { nums: nums, pre: pre }
    }

    static ParseManifestJson(jsonText) {
        if (Trim(String(jsonText)) = "")
            return ""
        try {
            parsed := Json.Parse(jsonText)
        } catch {
            return ""
        }
        if !(parsed is Map) || !parsed.Has("version")
            return ""
        ver := UpdateManager.NormalizeVersion(parsed["version"])
        if (ver = "")
            return ""
        ch := parsed.Has("channel") ? Trim(String(parsed["channel"])) : UpdateManager.DEFAULT_CHANNEL
        return Map(
            "version", ver,
            "channel", ch != "" ? ch : UpdateManager.DEFAULT_CHANNEL,
            "manifestUrl", parsed.Has("manifestUrl") ? Trim(String(parsed["manifestUrl"])) : "",
            "downloadUrl", parsed.Has("downloadUrl") ? Trim(String(parsed["downloadUrl"])) : "",
            "releaseUrl", parsed.Has("releaseUrl") ? Trim(String(parsed["releaseUrl"])) : "",
            "notes", parsed.Has("notes") ? String(parsed["notes"]) : ""
        )
    }

    /**
     * Garante que nenhum arquivo/pasta de dados do usuário possa ser sobrescrito.
     */
    static IsProtectedRelativePath(relPath) {
        norm := StrLower(LTrim(StrReplace(Trim(String(relPath)), "/", "\"), "\"))
        if (norm = "")
            return true
        if (norm = "settings.json" || norm = "profiles" || norm = "assets" || norm = ".git")
            return true
        if (SubStr(norm, 1, 9) = "profiles\" || SubStr(norm, 1, 7) = "assets\" || SubStr(norm, 1, 5) = ".git\")
            return true
        if (SubStr(norm, -4) = ".log")
            return true
        return false
    }

    /**
     * Consulta o manifesto remoto no GitHub via WinHTTP sem travar em caso offline.
     */
    CheckForUpdate(manifestUrl := "", timeoutMs := 5000) {
        localManifest := this.GetLocalManifest()
        localVer := UpdateManager.NormalizeVersion(localManifest.Get("version", UpdateManager.FALLBACK_VERSION))
        url := this.GetManifestUrl(manifestUrl)

        result := Map(
            "ok", false,
            "error", "",
            "localVersion", localVer,
            "remoteVersion", localVer,
            "updateAvailable", false,
            "notes", "",
            "downloadUrl", localManifest.Get("downloadUrl", ""),
            "releaseUrl", localManifest.Get("releaseUrl", "")
        )

        if (url = "") {
            result["error"] := "URL de verificação não configurada."
            return result
        }

        sep := InStr(url, "?") ? "&" : "?"
        reqUrl := url sep "t=" A_TickCount

        try {
            http := ComObject("WinHttp.WinHttpRequest.5.1")
            http.SetTimeouts(timeoutMs, timeoutMs, timeoutMs, timeoutMs)
            http.Open("GET", reqUrl, false)
            http.SetRequestHeader("User-Agent", "JoystickPxg-Updater/" localVer)
            http.SetRequestHeader("Cache-Control", "no-cache")
            http.Send()

            status := http.Status
            if (status != 200) {
                result["error"] := "Servidor retornou HTTP " status "."
                return result
            }
            body := http.ResponseText
        } catch as err {
            result["error"] := "Não foi possível consultar o GitHub: " err.Message
            return result
        }

        remote := UpdateManager.ParseManifestJson(body)
        if !(remote is Map) {
            result["error"] := "Manifesto remoto (version.json) inválido."
            return result
        }

        remoteVer := remote["version"]
        result["ok"] := true
        result["remoteVersion"] := remoteVer
        result["updateAvailable"] := (UpdateManager.CompareVersions(localVer, remoteVer) < 0)
        result["notes"] := remote.Get("notes", "")
        if (remote.Get("downloadUrl", "") != "")
            result["downloadUrl"] := remote["downloadUrl"]
        if (remote.Get("releaseUrl", "") != "")
            result["releaseUrl"] := remote["releaseUrl"]
        return result
    }

    /**
     * Localiza a raiz do projeto dentro de um ZIP extraído (suporta pasta aninhada do GitHub).
     */
    static FindExtractedAppRoot(extractDir) {
        root := RTrim(extractDir, "\/")
        if FileExist(root "\JoystickPxg.ahk")
            return root
        loop files root "\*", "D" {
            if FileExist(A_LoopFileFullPath "\JoystickPxg.ahk")
                return A_LoopFileFullPath
        }
        return ""
    }

    /**
     * Aplica atualização segura a partir de um diretório extraído para targetDir.
     * Copia apenas o motor do app (ENGINE_FILES + ENGINE_DIRS) e garante preservação
     * absoluta de profiles/, assets/ e settings.json.
     */
    static ApplySafeUpdateFromDir(sourceDir, targetDir) {
        srcRoot := UpdateManager.FindExtractedAppRoot(sourceDir)
        dstRoot := RTrim(targetDir, "\/")
        if (srcRoot = "") {
            return Map(
                "ok", false,
                "error", "Pasta de atualização inválida: JoystickPxg.ahk não encontrado.",
                "updatedFiles", 0
            )
        }
        if !DirExist(dstRoot)
            DirCreate(dstRoot)

        updatedCount := 0

        ; 1. Arquivos raiz do motor
        for fileName in UpdateManager.ENGINE_FILES {
            if UpdateManager.IsProtectedRelativePath(fileName)
                continue
            srcFile := srcRoot "\" fileName
            if FileExist(srcFile) {
                FileCopy(srcFile, dstRoot "\" fileName, true)
                updatedCount += 1
            }
        }

        ; 2. Diretórios do motor (src/, installer/, scripts/)
        for dirName in UpdateManager.ENGINE_DIRS {
            if UpdateManager.IsProtectedRelativePath(dirName)
                continue
            srcSub := srcRoot "\" dirName
            if !DirExist(srcSub)
                continue
            loop files srcSub "\*.*", "FR" {
                relPath := SubStr(A_LoopFileFullPath, StrLen(srcRoot) + 2)
                if UpdateManager.IsProtectedRelativePath(relPath)
                    continue
                dstFile := dstRoot "\" relPath
                SplitPath(dstFile, , &dstParent)
                if (dstParent != "" && !DirExist(dstParent))
                    DirCreate(dstParent)
                FileCopy(A_LoopFileFullPath, dstFile, true)
                updatedCount += 1
            }
        }

        ; 3. Garante que pastas de dados existam sem nunca sobrescrever nada dentro delas
        for scaffoldDir in UpdateManager.ASSET_SCAFFOLD_DIRS {
            fullScaffold := dstRoot "\" scaffoldDir
            if !DirExist(fullScaffold)
                DirCreate(fullScaffold)
        }

        return Map(
            "ok", true,
            "error", "",
            "updatedFiles", updatedCount,
            "sourceRoot", srcRoot,
            "preservedPaths", ["profiles/", "assets/", "settings.json"]
        )
    }

    /**
     * Baixa o pacote ZIP remoto, extrai em diretório temporário e aplica a atualização segura.
     */
    DownloadAndInstallUpdate(downloadUrl) {
        url := Trim(String(downloadUrl))
        if (url = "")
            return Map("ok", false, "error", "URL de download não informada.", "updatedFiles", 0)

        tmpBase := A_Temp "\JoystickPxg_update_" A_TickCount
        zipPath := tmpBase "\update.zip"
        extractDir := tmpBase "\extracted"

        try {
            DirCreate(tmpBase)
            DirCreate(extractDir)
            Download(url, zipPath)
            if !FileExist(zipPath)
                throw Error("Falha ao baixar o pacote de atualização.")

            psCmd := 'powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "Expand-Archive -LiteralPath '
                . "'" StrReplace(zipPath, "'", "''") "'"
                . ' -DestinationPath '
                . "'" StrReplace(extractDir, "'", "''") "'"
                . ' -Force"'
            exitCode := RunWait(psCmd, , "Hide")
            if (exitCode != 0)
                throw Error("Falha ao extrair o arquivo ZIP (código " exitCode ").")

            applyRes := UpdateManager.ApplySafeUpdateFromDir(extractDir, this.baseDir)
            try DirDelete(tmpBase, true)
            return applyRes
        } catch as err {
            try DirDelete(tmpBase, true)
            return Map("ok", false, "error", err.Message, "updatedFiles", 0)
        }
    }
}
