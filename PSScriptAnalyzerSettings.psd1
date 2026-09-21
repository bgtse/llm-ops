@{
    # Findings below Warning are advisory only and are not treated as failures.
    Severity = @('Error', 'Warning')

    ExcludeRules = @(
        # These scripts are interactive console tools. Their progress output is
        # the point, exactly as the echo lines in the .sh versions they mirror.
        # Write-Output would place that text on the pipeline, where a caller
        # capturing a return value would receive it by mistake.
        'PSAvoidUsingWriteHost'
    )
}
