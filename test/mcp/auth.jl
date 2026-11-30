@with_deardiary_test_db begin
    @testset verbose = true "mcp signs in again when the token is rejected" begin
        url = "http://127.0.0.1:9000"
        client = DearDiary.connect(url; username="default", password="default")
        client.token = "expired"
        backend = DearDiary.MCPRemoteBackend(client, url, "default", "default")
        spec = only(filter(s -> s.name == "list_projects", DearDiary.mcp_tool_specs()))

        outcome = DearDiary.mcp_call(spec, backend, Dict{String,Any}())
        @test !outcome.is_error
        @test backend.client.token != "expired"

        backend = DearDiary.MCPRemoteBackend(
            DearDiary.connect(url; token="expired"), url, nothing, nothing
        )
        outcome = DearDiary.mcp_call(spec, backend, Dict{String,Any}())
        @test outcome.is_error
        @test occursin("401", outcome.result["error"])
    end
end
