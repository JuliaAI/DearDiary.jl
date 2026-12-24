@testset verbose = true "load config" begin
    file = create_test_env_file(; host="0.0.0.0", port=9000)

    @testset "file exists" begin
        config = DearDiary.load_config(file)

        @test config.host == "0.0.0.0"
        @test config.port == 9000
        @test config.db_file == "deardiary_test.db"
        @test config.jwt_secret == "deardiary_secret"
        @test config.enable_auth == false
    end

    @testset "file does not exist" begin
        if (isfile(file))
            rm(file)
        end

        config = (DearDiary.load_config(file))
        @test config.host == "127.0.0.1"
        @test isempty(config.cors_origins)
    end

    @testset "allowed origins" begin
        path = joinpath(mktempdir(), ".env")
        for (value, origins) in (
            "" => String[],
            "*" => ["*"],
            "https://app.example.com, http://localhost:5173" =>
                ["https://app.example.com", "http://localhost:5173"],
        )
            write(path, "DEARDIARY_CORS_ORIGINS=$value\n")
            @test DearDiary.load_config(path).cors_origins == origins
        end
    end

    @testset "the sample file holds the defaults" begin
        sample = DearDiary.load_config(joinpath(pkgdir(DearDiary), ".env.sample"))
        defaults = DearDiary.load_config("")
        for field in fieldnames(DearDiary.APIConfig)
            @test getfield(sample, field) == getfield(defaults, field)
        end
    end
end

@testset verbose = true "run refuses default JWT secret with auth enabled" begin
    file = create_test_env_file(; enable_auth=true)
    try
        @test_throws ArgumentError DearDiary.run(; env_file=file)
    finally
        isfile(file) && (rm(file))
    end
end
