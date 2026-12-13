param(
    [string]$BaseUri = 'http://127.0.0.1:8080',
    [string]$PublicBaseUri = $BaseUri,
    [Parameter(Mandatory = $true)][string]$OwnerEmail,
    [Parameter(Mandatory = $true)][string]$OwnerPassword,
    [Parameter(Mandatory = $true)][string]$OtherEmail,
    [Parameter(Mandatory = $true)][string]$OtherPassword
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Net.Http

function Assert-That([bool]$Condition, [string]$Message) {
    if (-not $Condition) {
        throw $Message
    }
}

function Invoke-Api {
    param(
        [string]$Method,
        [string]$Path,
        [int]$ExpectedStatus,
        [string]$Token,
        [string]$Body,
        [string]$ContentType = 'application/json'
    )

    $request = [System.Net.Http.HttpRequestMessage]::new(
        [System.Net.Http.HttpMethod]::new($Method), "$($BaseUri.TrimEnd('/'))$Path"
    )
    $response = $null
    try {
        if ($Token) {
            $request.Headers.Authorization =
                [System.Net.Http.Headers.AuthenticationHeaderValue]::new('Bearer', $Token)
        }
        if ($PSBoundParameters.ContainsKey('Body')) {
            $request.Content = [System.Net.Http.StringContent]::new(
                $Body, [System.Text.Encoding]::UTF8, $ContentType
            )
        }
        $response = $client.SendAsync($request).GetAwaiter().GetResult()
        $status = [int]$response.StatusCode
        Assert-That ($status -eq $ExpectedStatus) "$Method $Path returned $status (expected $ExpectedStatus)"
        if ($status -eq 204) { return }
        [pscustomobject]@{
            Body = $response.Content.ReadAsStringAsync().GetAwaiter().GetResult() | ConvertFrom-Json
            Location = [string]$response.Headers.Location
        }
    } finally {
        if ($response) {
            $response.Dispose()
        }
        $request.Dispose()
    }
}

function Read-CaregiverPage([string]$Path, [int]$ExpectedStatus) {
    $response = $client.GetAsync("$($BaseUri.TrimEnd('/'))$Path").GetAwaiter().GetResult()
    try {
        Assert-That ([int]$response.StatusCode -eq $ExpectedStatus) 'Unexpected caregiver page status'
        Assert-That ($response.Content.Headers.ContentType.MediaType -eq 'text/html') 'Expected an HTML caregiver page'
        Assert-That ($response.Content.Headers.ContentType.CharSet -eq 'utf-8') 'Expected UTF-8 HTML'
        Assert-That ($response.Headers.CacheControl.NoStore) 'Caregiver pages must not be cached'
        Assert-That ($response.Headers.GetValues('Referrer-Policy') -contains 'no-referrer') 'Caregiver page must omit the referrer'
        Assert-That ($response.Headers.GetValues('X-Robots-Tag') -contains 'noindex') 'Caregiver page must opt out of indexing'
        Assert-That (($response.Headers.GetValues('Content-Security-Policy') -join '; ') -match "default-src 'none'") 'Expected a restrictive content policy'
        return $response.Content.ReadAsStringAsync().GetAwaiter().GetResult()
    } finally {
        $response.Dispose()
    }
}

$client = [System.Net.Http.HttpClient]::new()
$client.Timeout = [TimeSpan]::FromSeconds(15)

try {
    $loginPath = '/api/v1/auth/login'
    $registerPath = '/api/v1/auth/register'
    $newEmail = 'registration-' + [Guid]::NewGuid().ToString('N') + '@example.test'
    $newPassword = 'smoke-registration-2026'
    $registerBody = @{email = "  $($newEmail.ToUpperInvariant())  "; password = $newPassword} | ConvertTo-Json -Compress
    $registered = Invoke-Api -Method POST -Path $registerPath -Body $registerBody -ExpectedStatus 201
    Assert-That ($registered.Body.email -ceq $newEmail -and [bool]$registered.Body.id) 'Registration must return a normalized email and ID'
    Assert-That (@($registered.Body.PSObject.Properties).Count -eq 2) 'Registration must not return the password or a session'
    $duplicate = Invoke-Api -Method POST -Path $registerPath -Body $registerBody -ExpectedStatus 409
    Assert-That ($duplicate.Body.error.code -eq 'email_in_use') 'A normalized email must be unique'
    $invalid = Invoke-Api -Method POST -Path $registerPath -Body '{"email":"invalid","password":"short"}' -ExpectedStatus 422
    Assert-That ($invalid.Body.error.fields.email -eq 'invalid_email' -and $invalid.Body.error.fields.password -eq 'invalid_password') 'Invalid registration must report both fields'
    $newSession = Invoke-Api -Method POST -Path $loginPath -Body $registerBody -ExpectedStatus 200
    $newOwnerPets = Invoke-Api -Method GET -Path '/api/v1/pets' -Token $newSession.Body.accessToken -ExpectedStatus 200
    Assert-That (@($newOwnerPets.Body.items).Count -eq 0) 'A newly registered owner can sign in and starts with no pet profiles'
    $petsPath = '/api/v1/pets'
    $ownerLogin = @{ email = $OwnerEmail; password = $OwnerPassword } | ConvertTo-Json -Compress
    $otherLogin = @{ email = $OtherEmail; password = $OtherPassword } | ConvertTo-Json -Compress
    Assert-That ($OwnerEmail -ne $OtherEmail) 'Provide two different accounts'

    $ownerToken = (Invoke-Api -Method POST -Path $loginPath -ExpectedStatus 200 -Body $ownerLogin).Body.accessToken
    $otherToken = (Invoke-Api -Method POST -Path $loginPath -ExpectedStatus 200 -Body $otherLogin).Body.accessToken
    Assert-That ($ownerToken -and $otherToken) 'Both accounts must receive a bearer token'

    $missingToken = Invoke-Api -Method GET -Path $petsPath -ExpectedStatus 401
    Assert-That ($missingToken.Body.error.code -eq 'unauthenticated') 'Missing token error differs from contract'
    $invalidToken = Invoke-Api -Method POST -Path $petsPath -ExpectedStatus 401 -Token 'invalid-token' -Body '{}'
    Assert-That ($invalidToken.Body.error.code -eq 'unauthenticated') 'Invalid token error differs from contract'

    $name = 'Mia & <Moon> ' + [Guid]::NewGuid().ToString('N')
    $feeding = "8 AM`n" + '<b>Snack & water</b>'
    $payload = @{ name = " $name "; feedingInstructions = " $feeding " } | ConvertTo-Json -Compress
    $created = Invoke-Api -Method POST -Path $petsPath -ExpectedStatus 201 -Token $ownerToken -Body $payload
    Assert-That ($created.Body.name -ceq $name) 'Name should have surrounding space removed'
    Assert-That ($created.Body.feedingInstructions -ceq $feeding) 'Feeding instructions must preserve internal newlines'
    Assert-That ($created.Location -eq "$petsPath/$($created.Body.id)") 'Location must point to the created pet'
    Assert-That ($null -eq $created.Body.routines -and $null -eq $created.Body.medicationInstructions -and $null -eq $created.Body.emergencyContact) 'Optional fields default to null'

    $recent = Invoke-Api -Method POST -Path $petsPath -ExpectedStatus 201 -Token $ownerToken -Body '{"name":"Luna","feedingInstructions":"  "}'
    Assert-That ($null -eq $recent.Body.feedingInstructions) 'Blank feeding instructions must become null'

    $ownerDetail = Invoke-Api -Method GET -Path $created.Location -ExpectedStatus 200 -Token $ownerToken
    Assert-That ($ownerDetail.Body.id -eq $created.Body.id) 'Owner could not retrieve the new pet'
    $ownerList = Invoke-Api -Method GET -Path $petsPath -ExpectedStatus 200 -Token $ownerToken
    $ids = $ownerList.Body.items.id
    Assert-That ($ids[0] -eq $recent.Body.id -and $ids[1] -eq $created.Body.id) 'Owner list must be newest first'
    $otherList = Invoke-Api -Method GET -Path $petsPath -ExpectedStatus 200 -Token $otherToken
    Assert-That ($otherList.Body.items.id -notcontains $created.Body.id) 'A pet appeared in another owner list'
    $forbidden = Invoke-Api -Method GET -Path $created.Location -ExpectedStatus 404 -Token $otherToken
    Assert-That ($forbidden.Body.error.code -eq 'pet_not_found') 'A foreign pet must look unavailable'
    $badId = Invoke-Api -Method GET -Path "$petsPath/not-a-uuid" -ExpectedStatus 400 -Token $ownerToken
    Assert-That ($badId.Body.error.code -eq 'invalid_request') 'Bad UUID error differs from contract'

    $badBody = Invoke-Api -Method POST -Path $petsPath -ExpectedStatus 400 -Token $ownerToken -Body '{'
    Assert-That ($badBody.Body.error.code -eq 'invalid_request') 'Malformed JSON error differs from contract'
    $unsupported = Invoke-Api -Method POST -Path $petsPath -ExpectedStatus 415 -Token $ownerToken -Body '{}' -ContentType 'text/plain'
    Assert-That ($unsupported.Body.error.code -eq 'unsupported_media_type') 'Media type error differs from contract'
    $validation = Invoke-Api -Method POST -Path $petsPath -ExpectedStatus 422 -Token $ownerToken -Body '{"ownerId":"other","feedingInstructions":42}'
    Assert-That ($validation.Body.error.code -eq 'validation_failed') 'Validation error differs from contract'
    Assert-That ($validation.Body.error.fields.name -eq 'required') 'Missing name must be required'
    Assert-That ($validation.Body.error.fields.feedingInstructions -eq 'invalid_type') 'Non-text instructions must be rejected'
    Assert-That ($validation.Body.error.fields.ownerId -eq 'unknown_field') 'A client must not set the owner'

    $longPayload = @{ name = ('x' * 81); feedingInstructions = ('x' * 1001) } | ConvertTo-Json -Compress
    $longFields = (Invoke-Api -Method POST -Path $petsPath -ExpectedStatus 422 -Token $ownerToken -Body $longPayload).Body.error.fields
    Assert-That ($longFields.name -eq 'too_long' -and $longFields.feedingInstructions -eq 'too_long') 'Both length limits must be enforced'

    $sharePath = "$($created.Location)/share"
    $unauthenticatedShare = Invoke-Api -Method POST -Path $sharePath -ExpectedStatus 401
    Assert-That ($unauthenticatedShare.Body.error.code -eq 'unauthenticated') 'Share requires a valid session'
    $foreignShare = Invoke-Api -Method POST -Path $sharePath -ExpectedStatus 404 -Token $otherToken
    $missingShare = Invoke-Api -Method POST -Path "$petsPath/$([Guid]::NewGuid())/share" -ExpectedStatus 404 -Token $ownerToken
    Assert-That ($foreignShare.Body.error.code -eq 'pet_not_found' -and $missingShare.Body.error.code -eq 'pet_not_found') 'Missing and foreign pets must use the same share error'
    $badShareId = Invoke-Api -Method POST -Path "$petsPath/not-a-uuid/share" -ExpectedStatus 400 -Token $ownerToken
    Assert-That ($badShareId.Body.error.code -eq 'invalid_request') 'An invalid pet ID must be rejected'

    $requests = @(1..8 | ForEach-Object {
        $request = [System.Net.Http.HttpRequestMessage]::new(
            [System.Net.Http.HttpMethod]::Post, "$($BaseUri.TrimEnd('/'))$sharePath"
        )
        $request.Headers.Authorization =
            [System.Net.Http.Headers.AuthenticationHeaderValue]::new('Bearer', $ownerToken)
        $request
    })
    $tasks = @($requests | ForEach-Object { $client.SendAsync($_) })
    try {
        $urls = @($tasks | ForEach-Object {
            $response = $_.GetAwaiter().GetResult()
            try {
                Assert-That ([int]$response.StatusCode -eq 200) 'A concurrent share request failed'
                Assert-That ($response.Headers.CacheControl.NoStore) 'Share responses must not be cached'
                ($response.Content.ReadAsStringAsync().GetAwaiter().GetResult() | ConvertFrom-Json).url
            } finally {
                $response.Dispose()
            }
        })
    } finally {
        $requests | ForEach-Object { $_.Dispose() }
    }
    $shareOrigin = $PublicBaseUri.TrimEnd('/')
    $expectedUrl = '^' + [regex]::Escape($shareOrigin) + '/s/[0-9a-f]{64}$'
    Assert-That ($urls.Count -eq 8 -and @($urls | Select-Object -Unique).Count -eq 1) 'Concurrent share calls must return one active URL'
    Assert-That ($urls[0] -cmatch $expectedUrl) 'Share URL must use the configured origin and an opaque token'

    $reused = Invoke-Api -Method POST -Path $sharePath -ExpectedStatus 200 -Token $ownerToken
    $distinct = Invoke-Api -Method POST -Path "$($recent.Location)/share" -ExpectedStatus 200 -Token $ownerToken
    Assert-That ($reused.Body.url -ceq $urls[0]) 'Repeating share must reuse the active URL'
    Assert-That ($distinct.Body.url -cmatch $expectedUrl -and $distinct.Body.url -cne $urls[0]) 'Different pets must receive different URLs'


    $page = Read-CaregiverPage ([Uri]$urls[0]).AbsolutePath 200
    Assert-That ($page.Contains('Mia &amp; &lt;Moon&gt; ')) 'Expected the escaped pet name on the public page'
    Assert-That ($page.Contains("8 AM`n&lt;b&gt;Snack &amp; water&lt;/b&gt;")) 'Expected escaped instructions with line breaks intact'
    Assert-That (-not $page.Contains('<b>Snack & water</b>')) 'Profile content must be rendered as text'
    Assert-That (-not $page.Contains($created.Body.id) -and -not $page.Contains($OwnerEmail)) 'The page must not contain private account data'

    $emptyPage = Read-CaregiverPage ([Uri]$distinct.Body.url).AbsolutePath 200
    Assert-That ($emptyPage.Contains('<h1>Luna</h1>') -and -not $emptyPage.Contains('Feeding instructions')) 'Absent instructions must be omitted'
    $unknownPage = Read-CaregiverPage ("/s/" + ('0' * 64)) 404
    $malformedPage = Read-CaregiverPage '/s/not-a-share-token' 404
    Assert-That ($unknownPage -ceq $malformedPage -and $unknownPage.Contains('Link unavailable')) 'Unknown and malformed links must show the same error page'


    $patchBody = '{"routines":"Evening walk","medicationInstructions":"See care label","emergencyContact":{"name":"Care coordinator","phone":"555-0100"}}'
    $foreignPatch = Invoke-Api -Method PATCH -Path $created.Location -ExpectedStatus 404 -Token $otherToken -Body $patchBody
    Assert-That ($foreignPatch.Body.error.code -eq 'pet_not_found') 'Only the owner can update a profile'
    $badContact = Invoke-Api -Method PATCH -Path $created.Location -ExpectedStatus 422 -Token $ownerToken -Body '{"emergencyContact":{"name":"Contact"}}'
    Assert-That ($badContact.Body.error.fields.'emergencyContact.phone' -eq 'required') 'A contact requires a name and phone'
    $updated = Invoke-Api -Method PATCH -Path $created.Location -ExpectedStatus 200 -Token $ownerToken -Body $patchBody
    Assert-That ($updated.Body.name -eq $name -and $updated.Body.feedingInstructions -ceq $feeding) 'PATCH must preserve omitted fields'
    Assert-That ($updated.Body.emergencyContact.phone -eq '555-0100') 'Owner must receive the saved contact'
    $reopened = Read-CaregiverPage ([Uri]$urls[0]).AbsolutePath 200
    Assert-That ($reopened.Contains('Evening walk') -and $reopened.Contains('See care label')) 'Existing links should show shared updates'
    Assert-That (-not $reopened.Contains('Care coordinator') -and -not $reopened.Contains('555-0100')) 'The public page must keep the contact private'

    $previewPath = "$sharePath/preview"
    $null = Invoke-Api -Method GET -Path $previewPath -ExpectedStatus 404 -Token $otherToken
    $preview = Invoke-Api -Method GET -Path $previewPath -ExpectedStatus 200 -Token $ownerToken
    Assert-That ($preview.Body.canIncludeEmergencyContact -and $null -eq $preview.Body.emergencyContact) 'The initial preview must keep the contact private'
    $withContact = Invoke-Api -Method GET -Path "${previewPath}?includeEmergencyContact=true" -ExpectedStatus 200 -Token $ownerToken
    Assert-That ($withContact.Body.emergencyContact.phone -eq '555-0100') 'Opt-in preview must include the contact'
    $stillPrivate = Read-CaregiverPage ([Uri]$urls[0]).AbsolutePath 200
    Assert-That (-not $stillPrivate.Contains('555-0100')) 'Previewing a change must not publish it'
    $enabled = Invoke-Api -Method POST -Path $sharePath -ExpectedStatus 200 -Token $ownerToken -Body '{"includeEmergencyContact":true}'
    Assert-That ($enabled.Body.url -ceq $urls[0]) 'Opting in must reuse the active URL'
    $publicContact = Read-CaregiverPage ([Uri]$urls[0]).AbsolutePath 200
    Assert-That ($publicContact.Contains('Care coordinator') -and $publicContact.Contains('555-0100')) 'Confirmed contact must match the preview'
    $null = Invoke-Api -Method POST -Path $sharePath -ExpectedStatus 200 -Token $ownerToken
    $savedPreview = Invoke-Api -Method GET -Path $previewPath -ExpectedStatus 200 -Token $ownerToken
    Assert-That ($savedPreview.Body.emergencyContact.phone -eq '555-0100') 'An empty share request must preserve the saved setting'
    $disabled = Invoke-Api -Method POST -Path $sharePath -ExpectedStatus 200 -Token $ownerToken -Body '{"includeEmergencyContact":false}'
    Assert-That ($disabled.Body.url -ceq $urls[0]) 'Opting out must reuse the active URL'
    $hiddenContact = Read-CaregiverPage ([Uri]$urls[0]).AbsolutePath 200
    Assert-That (-not $hiddenContact.Contains('555-0100')) 'Opting out must hide the contact from existing links'


    $null = Invoke-Api -Method DELETE -Path $sharePath -ExpectedStatus 401
    $foreignRevocation = Invoke-Api -Method DELETE -Path $sharePath -ExpectedStatus 404 -Token $otherToken
    Assert-That ($foreignRevocation.Body.error.code -eq 'pet_not_found') 'Only the owner can revoke a link'
    $null = Invoke-Api -Method POST -Path $sharePath -ExpectedStatus 200 -Token $ownerToken -Body '{"includeEmergencyContact":true}'
    $null = Invoke-Api -Method DELETE -Path $sharePath -ExpectedStatus 204 -Token $ownerToken
    $null = Invoke-Api -Method DELETE -Path $sharePath -ExpectedStatus 204 -Token $ownerToken
    $revoked = Read-CaregiverPage ([Uri]$urls[0]).AbsolutePath 404
    Assert-That ($revoked.Contains('Link unavailable')) 'The old link must return a friendly 404 immediately'

    $replacementLink = Invoke-Api -Method POST -Path $sharePath -ExpectedStatus 200 -Token $ownerToken
    Assert-That ($replacementLink.Body.url -cne $urls[0]) 'A replacement link must use a new token'
    $regenerated = Read-CaregiverPage ([Uri]$replacementLink.Body.url).AbsolutePath 200
    Assert-That ($regenerated.Contains('See care label') -and -not $regenerated.Contains('555-0100')) 'Replacement links must show the profile with the contact hidden by default'
    $null = Read-CaregiverPage ([Uri]$urls[0]).AbsolutePath 404

    $null = Invoke-Api -Method PATCH -Path $created.Location -ExpectedStatus 200 -Token $ownerToken -Body '{"routines":null,"emergencyContact":null}'
    $afterClear = Invoke-Api -Method GET -Path $created.Location -ExpectedStatus 200 -Token $ownerToken
    Assert-That ($null -eq $afterClear.Body.routines -and $null -eq $afterClear.Body.emergencyContact -and $afterClear.Body.medicationInstructions -eq 'See care label') 'Explicit null must clear only the specified fields'

    Write-Output 'Verified owner registration, sign-in, pet ownership, and share links.'
} finally {
    $client.Dispose()
}
