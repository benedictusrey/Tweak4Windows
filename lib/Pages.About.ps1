# Pages.About.ps1 - part of Tweak4Windows
# About page: application identity, feature and safety summary, developer
# credit, and the MIT license.

$script:T4WAboutBuilt = $false
$script:T4WDeveloperUrl = 'https://github.com/benedictusrey'

function Open-T4WDeveloperProfile {
    try {
        Start-Process -FilePath $script:T4WDeveloperUrl -ErrorAction Stop | Out-Null
    } catch {
        Show-T4WInfo -Title 'Could not open the profile' -Message 'Open the link in your browser to visit the Tweak4Windows developer profile.' -Detail $script:T4WDeveloperUrl
    }
}

function Initialize-T4WAboutPage {
    if ($script:T4WAboutBuilt) { return }
    $panel = $script:T4WWindow.FindName('AboutPanel')
    if ($null -eq $panel) { return }

    $versionText = $script:T4WWindow.FindName('AboutVersion')
    if ($null -ne $versionText) { $versionText.Text = 'v' + $script:T4WVersion }

    $footer = $script:T4WWindow.FindName('AboutFooter')
    if ($null -ne $footer) {
        $footer.Text = 'Tweak4Windows ' + $script:T4WVersion + ' - local state - no installer'
    }

    $licenseText = $script:T4WWindow.FindName('AboutLicenseText')
    if ($null -ne $licenseText) {
        $licensePath = Join-Path $script:T4WRoot 'LICENSE'
        $text = ''
        if (Test-Path -LiteralPath $licensePath) {
            try { $text = [System.IO.File]::ReadAllText($licensePath).Trim() } catch { }
        }
        if ([string]::IsNullOrWhiteSpace($text)) {
            $text = @'
MIT License

Copyright (c) 2026 Benedictus RH

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
'@
        }
        $licenseText.Text = $text.Trim()
    }

    foreach ($name in @('DeveloperLink', 'GitHubLink')) {
        $link = $script:T4WWindow.FindName($name)
        if ($null -eq $link) { continue }
        $link.Add_RequestNavigate({
            param($sender, $eventArgs)
            $eventArgs.Handled = $true
            Open-T4WDeveloperProfile
        })
    }

    $icon = $script:T4WWindow.FindName('AboutIcon')
    if ($null -ne $icon -and $null -ne $script:T4WBrandImage) {
        $icon.Source = $script:T4WBrandImage
    }

    $script:T4WAboutBuilt = $true
}

function Show-T4WAboutPage {
    Initialize-T4WAboutPage
}
