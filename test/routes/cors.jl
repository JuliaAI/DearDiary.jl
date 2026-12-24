@with_deardiary_test_db begin
    @testset verbose = true "requests from web pages" begin
        listed = DearDiary._DEARDIARY_APICONFIG.cors_origins
        app = "https://app.example.com"
        function send(method, origin)
            body = method == "POST" ? JSON.json(Dict("name" => origin)) : ""
            url = "http://127.0.0.1:9000/project/"
            return HTTP.request(
                method, url, ["Origin" => origin], body; status_exception=false
            )
        end
        allow_origin(response) = HTTP.header(response, "Access-Control-Allow-Origin")

        @testset "an origin that is not listed is refused" begin
            for origin in (app, "null"), method in ("GET", "POST", "OPTIONS")
                response = send(method, origin)
                data = JSON.parse(String(response.body), Dict{String,Any})

                @test response.status == HTTP.StatusCodes.FORBIDDEN
                @test data["code"] == "ORIGIN_NOT_ALLOWED"
                @test isempty(allow_origin(response))
            end
            @test isempty(DearDiary.get_projects())
        end

        @testset "a page served by the API itself is answered" begin
            @test send("POST", "http://127.0.0.1:9000").status == HTTP.StatusCodes.CREATED
            @test send("POST", "http://127.0.0.1:9001").status == HTTP.StatusCodes.FORBIDDEN
        end

        @testset "every listed origin is answered" begin
            append!(listed, [app, "http://localhost:5173"])
            for origin in listed
                preflight = send("OPTIONS", origin)
                methods = HTTP.header(preflight, "Access-Control-Allow-Methods")
                @test preflight.status == HTTP.StatusCodes.OK
                @test allow_origin(preflight) == origin
                @test occursin("DELETE", methods)

                response = send("POST", origin)
                @test response.status == HTTP.StatusCodes.CREATED
                @test allow_origin(response) == origin
                @test HTTP.header(response, "Vary") == "Origin"
            end
            refused = send("POST", "https://other.example.com")
            @test refused.status == HTTP.StatusCodes.FORBIDDEN
            empty!(listed)
        end

        @testset "a wildcard answers any origin" begin
            push!(listed, "*")
            response = send("POST", "https://other.example.com")
            @test response.status == HTTP.StatusCodes.CREATED
            @test allow_origin(response) == "*"
            empty!(listed)
        end
    end
end
