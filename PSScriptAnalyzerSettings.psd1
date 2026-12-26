# Rules of PSScriptAnalyzer for tests/windows.ps1.
@{
    Severity = @('Error', 'Warning')
    ExcludeRules = @(
        # The scripts talk to a person at the console.
        'PSAvoidUsingWriteHost'
        # Internal helpers, not cmdlets of a module.
        'PSUseShouldProcessForStateChangingFunctions'
        'PSUseSingularNouns'
        # It does not see parameters that are used in the script blocks of the steps.
        'PSReviewUnusedParameter'
        # Complains about names of PowerShell Core on Windows PowerShell.
        'PSAvoidOverwritingBuiltInCmdlets'
        # The prompt function runs outside of the profile's scope and reads them there.
        'PSAvoidGlobalVars'
        # zoxide prints its shell integration, and is meant to be loaded this way.
        'PSAvoidUsingInvokeExpression'
    )
}
