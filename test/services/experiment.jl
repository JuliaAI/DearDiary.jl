@with_deardiary_test_db begin
    @testset verbose = true "experiment service" begin
        @testset verbose = true "create experiment" begin
            @testset "with existing project" begin
                user = DearDiary.get_user_by_username("default")
                project_id, _ = DearDiary.create_project(user.id, "Test Project")

                experiment_id, result = DearDiary.create_experiment(
                    project_id, DearDiary.IN_PROGRESS, "Service Test Experiment"
                )

                @test experiment_id isa String
                @test !isempty(experiment_id)
                @test result === DearDiary.Created
            end

            @testset "with non-existing project" begin
                experiment_id, result = DearDiary.create_experiment(
                    "00000000-0000-0000-0000-000000000000",
                    DearDiary.IN_PROGRESS,
                    "Service Test Experiment",
                )

                @test isnothing(experiment_id)
                @test result === DearDiary.Unprocessable
            end

            @testset "with invalid status" begin
                user = DearDiary.get_user_by_username("default")
                project_id, _ = DearDiary.create_project(user.id, "Test Project")

                experiment_id, result = DearDiary.create_experiment(
                    project_id, 9999, "Service Test Experiment"
                )

                @test isnothing(experiment_id)
                @test result === DearDiary.Unprocessable
            end
        end
        @testset verbose = true "get experiment by id" begin
            @testset "existing experiment" begin
                user = DearDiary.get_user_by_username("default")
                project_id, _ = DearDiary.create_project(user.id, "Test Project")
                experiment_id, _ = DearDiary.create_experiment(
                    project_id, DearDiary.IN_PROGRESS, "Service Test Experiment"
                )

                experiment = DearDiary.get_experiment(experiment_id)

                @test experiment isa DearDiary.Experiment
                @test experiment.id == experiment_id
                @test experiment.project_id == project_id
                @test experiment.status_id == Integer(DearDiary.IN_PROGRESS)
                @test experiment.name == "Service Test Experiment"
            end

            @testset "non-existing experiment" begin
                experiment = DearDiary.get_experiment(
                    "00000000-0000-0000-0000-000000000000"
                )

                @test isnothing(experiment)
            end
        end

        @testset verbose = true "get experiments" begin
            user = DearDiary.get_user_by_username("default")
            project_id, _ = DearDiary.create_project(user.id, "Test Project")
            experiment_id1, _ = DearDiary.create_experiment(
                project_id, DearDiary.IN_PROGRESS, "Service Test Experiment 1"
            )
            experiment_id2, _ = DearDiary.create_experiment(
                project_id, DearDiary.IN_PROGRESS, "Service Test Experiment 2"
            )

            experiments = DearDiary.get_experiments(project_id)

            @test experiments isa Array{DearDiary.Experiment,1}
            @test length(experiments) == 2
        end

        @testset verbose = true "update experiment" begin
            @testset "with non-existing id" begin
                result = DearDiary.update_experiment(
                    "00000000-0000-0000-0000-000000000000",
                    DearDiary.FINISHED,
                    "Updated Experiment",
                    "Updated description",
                    Dates.now(),
                )

                @test result === DearDiary.Unprocessable
            end

            @testset "with existing id" begin
                user = DearDiary.get_user_by_username("default")
                project_id, _ = DearDiary.create_project(user.id, "Test Project")
                experiment_id, _ = DearDiary.create_experiment(
                    project_id, DearDiary.IN_PROGRESS, "Service Test Experiment"
                )

                update_result = DearDiary.update_experiment(
                    experiment_id,
                    DearDiary.FINISHED,
                    "Updated Service Test Experiment",
                    "Updated description",
                    Dates.now(),
                )
                @test update_result === DearDiary.Updated

                experiment = DearDiary.get_experiment(experiment_id)

                @test experiment isa DearDiary.Experiment
                @test experiment.status_id == Integer(DearDiary.FINISHED)
                @test experiment.name == "Updated Service Test Experiment"
                @test experiment.description == "Updated description"
                @test experiment.end_date isa DateTime
            end

            @testset "without a status" begin
                user = DearDiary.get_user_by_username("default")
                project_id, _ = DearDiary.create_project(user.id, "Test Project")
                experiment_id, _ = DearDiary.create_experiment(
                    project_id, DearDiary.IN_PROGRESS, "Service Test Experiment"
                )

                result = DearDiary.update_experiment(
                    experiment_id, nothing, nothing, "Only the description", nothing
                )
                @test result === DearDiary.Updated

                experiment = DearDiary.get_experiment(experiment_id)
                @test experiment.description == "Only the description"
                @test experiment.status_id == Integer(DearDiary.IN_PROGRESS)
                @test experiment.name == "Service Test Experiment"
                @test isnothing(experiment.end_date)

                # Nothing to change is a no-op, not an error.
                @test DearDiary.update_experiment(
                    experiment_id, nothing, nothing, nothing, nothing
                ) === DearDiary.Updated
            end

            @testset "with invalid status" begin
                user = DearDiary.get_user_by_username("default")
                project_id, _ = DearDiary.create_project(user.id, "Test Project")
                experiment_id, _ = DearDiary.create_experiment(
                    project_id, DearDiary.IN_PROGRESS, "Service Test Experiment"
                )

                result = DearDiary.update_experiment(
                    experiment_id,
                    9999,
                    "Updated Experiment",
                    "Updated description",
                    Dates.now(),
                )

                @test result === DearDiary.Unprocessable
            end
        end

        @testset verbose = true "delete experiment" begin
            user = DearDiary.get_user_by_username("default")
            project_id, _ = DearDiary.create_project(user.id, "Test Project")
            experiment_id, _ = DearDiary.create_experiment(
                project_id, DearDiary.IN_PROGRESS, "Service Test Experiment"
            )
            DearDiary.create_iteration(experiment_id)
            DearDiary.create_resource(
                experiment_id, "Test Resource", UInt8[0x00, 0x01, 0x02]
            )

            @test DearDiary.delete_experiment(experiment_id)
            @test isnothing((DearDiary.get_experiment(experiment_id)))
        end

        @testset verbose = true "delete experiment with a logged sweep" begin
            user = DearDiary.get_user_by_username("default")
            project_id, _ = DearDiary.create_project(user.id, "Sweep Project")
            experiment_id, _ = DearDiary.create_experiment(
                project_id, DearDiary.IN_PROGRESS, "Sweep"
            )
            driver_id, _ = DearDiary.create_iteration(experiment_id)
            trial_id, _ = DearDiary.create_iteration(
                experiment_id; parent_iteration_id=driver_id
            )
            fold_id, _ = DearDiary.create_iteration(
                experiment_id; parent_iteration_id=trial_id
            )
            for iteration_id in (driver_id, trial_id, fold_id)
                DearDiary.create_parameter(iteration_id, "max_depth", 3)
                DearDiary.create_metric(iteration_id, "accuracy", 0.9)
            end

            @test DearDiary.delete_experiment(experiment_id)
            @test isnothing(DearDiary.get_experiment(experiment_id))
            @test isempty(DearDiary.get_iterations(experiment_id))
        end

        @testset verbose = true "get project id" begin
            user = DearDiary.get_user_by_username("default")
            project_id, _ = DearDiary.create_project(user.id, "Test Project")
            experiment_id, _ = DearDiary.create_experiment(
                project_id, DearDiary.IN_PROGRESS, "Test experiment"
            )

            experiment = DearDiary.get_experiment(experiment_id)
            @test (DearDiary.get_project_id(experiment)) == project_id
        end

        @testset verbose = true "get experiments paginated" begin
            user = DearDiary.get_user_by_username("default")
            project_id, _ = DearDiary.create_project(user.id, "Pagination Project")
            for i in 1:5
                DearDiary.create_experiment(project_id, DearDiary.IN_PROGRESS, "Exp $(i)")
            end

            page = DearDiary.get_experiments(project_id, DearDiary.Pagination(2, 0))
            @test page isa DearDiary.PaginatedResponse{DearDiary.Experiment}
            @test (length(page.data)) == 2
            @test page.total == 5
            @test page.limit == 2
            @test page.offset == 0

            page2 = DearDiary.get_experiments(project_id, DearDiary.Pagination(2, 2))
            @test (length(page2.data)) == 2
            @test page2.offset == 2
            @test page.data[1].id != page2.data[1].id

            beyond = DearDiary.get_experiments(project_id, DearDiary.Pagination(10, 99))
            @test isempty(beyond.data)
            @test beyond.total == 5
        end

        @testset verbose = true "delete experiment is refused while a version is registered" begin
            user = DearDiary.get_user_by_username("default")
            project_id, _ = DearDiary.create_project(user.id, "Registered experiment")
            experiment_id, _ = DearDiary.create_experiment(
                project_id, DearDiary.IN_PROGRESS, "E"
            )
            iteration_id, _ = DearDiary.create_iteration(experiment_id)
            other_id, _ = DearDiary.create_iteration(experiment_id)
            resource_id, _ = DearDiary.create_resource(experiment_id, "w.bin", UInt8[1, 2])
            model_id, _ = DearDiary.create_model(project_id, "forest")
            version_id, _ = DearDiary.create_modelversion(
                model_id, iteration_id, resource_id, "v1"
            )

            @test length(
                DearDiary.get_modelversions(DearDiary.Experiment, experiment_id)
            ) == 1
            @test !DearDiary.delete_experiment(experiment_id)
            @test !isnothing(DearDiary.get_iteration(other_id))
            @test !isnothing(DearDiary.get_resource(resource_id))

            @test DearDiary.delete_modelversion(version_id)
            @test DearDiary.delete_experiment(experiment_id)
            @test isnothing(DearDiary.get_iteration(other_id))
            @test !DearDiary.delete_experiment(experiment_id)
        end
    end
end
