@with_deardiary_test_db begin
    @testset verbose = true "iteration service" begin
        @testset verbose = true "create iteration" begin
            @testset "with existing experiment" begin
                user = DearDiary.get_user_by_username("default")
                project_id, _ = DearDiary.create_project(user.id, "Test Project")
                experiment_id, _ = DearDiary.create_experiment(
                    project_id, DearDiary.IN_PROGRESS, "Test experiment"
                )

                iteration_id, result = DearDiary.create_iteration(experiment_id)

                @test iteration_id isa String
                @test !isempty(iteration_id)
                @test result === DearDiary.Created
            end

            @testset "with non-existing experiment" begin
                iteration_id, result = DearDiary.create_iteration(
                    "00000000-0000-0000-0000-000000000000"
                )

                @test isnothing(iteration_id)
                @test result === DearDiary.Unprocessable
            end

            @testset "default status is RUNNING with no parent" begin
                user = DearDiary.get_user_by_username("default")
                project_id, _ = DearDiary.create_project(user.id, "Lineage Project")
                experiment_id, _ = DearDiary.create_experiment(
                    project_id, DearDiary.IN_PROGRESS, "Lineage Experiment"
                )
                iteration_id, _ = DearDiary.create_iteration(experiment_id)
                iteration = DearDiary.get_iteration(iteration_id)

                @test iteration.status_id == (Integer(DearDiary.RUNNING))
                @test isnothing(iteration.parent_iteration_id)
                @test isempty(iteration.error_message)
            end

            @testset "with parent iteration in same experiment" begin
                user = DearDiary.get_user_by_username("default")
                project_id, _ = DearDiary.create_project(user.id, "Lineage Project")
                experiment_id, _ = DearDiary.create_experiment(
                    project_id, DearDiary.IN_PROGRESS, "Lineage Experiment"
                )
                parent_id, _ = DearDiary.create_iteration(experiment_id)

                child_id, result = DearDiary.create_iteration(
                    experiment_id; parent_iteration_id=parent_id
                )

                @test child_id isa String
                @test !isempty(child_id)
                child = DearDiary.get_iteration(child_id)
                @test child.parent_iteration_id == parent_id
            end

            @testset "with parent iteration from another experiment" begin
                user = DearDiary.get_user_by_username("default")
                project_id, _ = DearDiary.create_project(user.id, "Lineage Project")
                experiment_a, _ = DearDiary.create_experiment(
                    project_id, DearDiary.IN_PROGRESS, "Exp A"
                )
                experiment_b, _ = DearDiary.create_experiment(
                    project_id, DearDiary.IN_PROGRESS, "Exp B"
                )
                parent_id, _ = DearDiary.create_iteration(experiment_a)

                child_id, result = DearDiary.create_iteration(
                    experiment_b; parent_iteration_id=parent_id
                )
                @test isnothing(child_id)
                @test result === DearDiary.Unprocessable
            end

            @testset "with non-existing parent" begin
                user = DearDiary.get_user_by_username("default")
                project_id, _ = DearDiary.create_project(user.id, "Lineage Project")
                experiment_id, _ = DearDiary.create_experiment(
                    project_id, DearDiary.IN_PROGRESS, "Lineage Experiment"
                )

                child_id, result = DearDiary.create_iteration(
                    experiment_id;
                    parent_iteration_id="00000000-0000-0000-0000-000000000000",
                )
                @test isnothing(child_id)
                @test result === DearDiary.Unprocessable
            end
        end

        @testset verbose = true "get child iterations" begin
            user = DearDiary.get_user_by_username("default")
            project_id, _ = DearDiary.create_project(user.id, "Children Project")
            experiment_id, _ = DearDiary.create_experiment(
                project_id, DearDiary.IN_PROGRESS, "Children Experiment"
            )
            parent_id, _ = DearDiary.create_iteration(experiment_id)
            DearDiary.create_iteration(experiment_id; parent_iteration_id=parent_id)
            DearDiary.create_iteration(experiment_id; parent_iteration_id=parent_id)
            # Unrelated top-level iteration in the same experiment shouldn't appear.
            DearDiary.create_iteration(experiment_id)

            children = DearDiary.get_child_iterations(parent_id)
            @test children isa Array{DearDiary.Iteration,1}
            @test (length(children)) == 2
            @test all(c -> c.parent_iteration_id == parent_id, children)

            # Deleting the parent keeps its children; the service clears their parent pointer.
            @test DearDiary.delete_iteration(parent_id)
            survivors = DearDiary.get_iterations(experiment_id)
            orphans = filter(i -> isnothing(i.parent_iteration_id), survivors)
            # The unrelated top-level iteration plus the two former children whose parent
            # pointer the service set to NULL before the delete.
            @test (length(orphans)) == 3
        end

        @testset verbose = true "get iteration by id" begin
            @testset "existing iteration" begin
                user = DearDiary.get_user_by_username("default")
                project_id, _ = DearDiary.create_project(user.id, "Test Project")
                experiment_id, _ = DearDiary.create_experiment(
                    project_id, DearDiary.IN_PROGRESS, "Test experiment"
                )
                iteration_id, _ = DearDiary.create_iteration(experiment_id)

                iteration = DearDiary.get_iteration(iteration_id)

                @test iteration isa DearDiary.Iteration
                @test iteration.id == iteration_id
                @test iteration.experiment_id == experiment_id
                @test iteration.created_date isa DateTime
            end

            @testset "non-existing iteration" begin
                iteration = DearDiary.get_iteration("00000000-0000-0000-0000-000000000000")

                @test isnothing(iteration)
            end
        end

        @testset verbose = true "get iterations" begin
            user = DearDiary.get_user_by_username("default")
            project_id, _ = DearDiary.create_project(user.id, "Test Project")
            experiment_id, _ = DearDiary.create_experiment(
                project_id, DearDiary.IN_PROGRESS, "Test experiment"
            )
            DearDiary.create_iteration(experiment_id)
            DearDiary.create_iteration(experiment_id)

            iterations = DearDiary.get_iterations(experiment_id)

            @test iterations isa Array{DearDiary.Iteration,1}
            @test length(iterations) == 2
        end

        @testset verbose = true "update iteration" begin
            @testset "with non-existing id" begin
                result = DearDiary.update_iteration(
                    "00000000-0000-0000-0000-000000000000", "Updated iteration notes", now()
                )

                @test result === DearDiary.Unprocessable
            end

            @testset "with existing id" begin
                user = DearDiary.get_user_by_username("default")
                project_id, _ = DearDiary.create_project(user.id, "Test Project")
                experiment_id, _ = DearDiary.create_experiment(
                    project_id, DearDiary.IN_PROGRESS, "Test experiment"
                )
                iteration_id, _ = DearDiary.create_iteration(experiment_id)

                iteration = DearDiary.get_iteration(iteration_id)

                @test isempty(iteration.notes)
                @test iteration.created_date isa DateTime
                @test isnothing(iteration.end_date)

                update_result = DearDiary.update_iteration(
                    iteration_id, "Updated iteration notes", now()
                )
                @test update_result === DearDiary.Updated

                updated_iteration = DearDiary.get_iteration(iteration_id)

                @test updated_iteration.id == iteration_id
                @test updated_iteration.experiment_id == experiment_id
                @test updated_iteration.notes == "Updated iteration notes"
                @test updated_iteration.created_date isa DateTime
                @test updated_iteration.end_date isa DateTime
            end
        end

        @testset verbose = true "delete iteration" begin
            user = DearDiary.get_user_by_username("default")
            project_id, _ = DearDiary.create_project(user.id, "Test Project")
            experiment_id, _ = DearDiary.create_experiment(
                project_id, DearDiary.IN_PROGRESS, "Test experiment"
            )
            iteration_id, _ = DearDiary.create_iteration(experiment_id)

            @test DearDiary.delete_iteration(iteration_id)
            @test isnothing((DearDiary.get_iteration(iteration_id)))
        end

        @testset verbose = true "delete a parent whose children logged data" begin
            user = DearDiary.get_user_by_username("default")
            project_id, _ = DearDiary.create_project(user.id, "Sweep Project")
            experiment_id, _ = DearDiary.create_experiment(
                project_id, DearDiary.IN_PROGRESS, "Sweep"
            )
            driver_id, _ = DearDiary.create_iteration(experiment_id)
            DearDiary.create_metric(driver_id, "best_accuracy", 0.9)
            trial_id, _ = DearDiary.create_iteration(
                experiment_id; parent_iteration_id=driver_id
            )
            DearDiary.create_parameter(trial_id, "max_depth", 3)
            DearDiary.create_metric(trial_id, "accuracy", 0.9)
            DearDiary.add_tag(DearDiary.Iteration, trial_id, "baseline")
            model_id, _ = DearDiary.create_model(project_id, "forest")
            DearDiary.create_modelversion(model_id, trial_id, nothing, "v1")

            @test DearDiary.delete_iteration(driver_id)
            @test isnothing(DearDiary.get_iteration(driver_id))
            # The trial lives on as a standalone run with everything it logged.
            @test isnothing(DearDiary.get_iteration(trial_id).parent_iteration_id)
            @test length(DearDiary.get_parameters(trial_id)) == 1
            @test length(DearDiary.get_metrics(trial_id)) == 1
            @test length(DearDiary.get_tags(DearDiary.Iteration, trial_id)) == 1
            @test length(DearDiary.get_modelversions(DearDiary.Iteration, trial_id)) == 1
        end

        @testset verbose = true "with_iteration" begin
            @testset "closes on success" begin
                user = DearDiary.get_user_by_username("default")
                project_id, _ = DearDiary.create_project(user.id, "Withiter Project")
                experiment_id, _ = DearDiary.create_experiment(
                    project_id, DearDiary.IN_PROGRESS, "Withiter Experiment"
                )

                captured_id = DearDiary.with_iteration(experiment_id) do iter
                    @test iter isa DearDiary.Iteration
                    @test isnothing(iter.end_date)
                    @test iter.status_id == (Integer(DearDiary.RUNNING))
                    iter.id
                end

                iteration = DearDiary.get_iteration(captured_id)
                @test !(isnothing(iteration.end_date))
                @test iteration.status_id == (Integer(DearDiary.SUCCEEDED))
                @test isempty(iteration.error_message)
            end

            @testset "closes on failure and rethrows" begin
                user = DearDiary.get_user_by_username("default")
                project_id, _ = DearDiary.create_project(user.id, "Withiter Crash Project")
                experiment_id, _ = DearDiary.create_experiment(
                    project_id, DearDiary.IN_PROGRESS, "Withiter Crash Experiment"
                )

                captured_id = Ref{String}("")
                @test_throws ErrorException DearDiary.with_iteration(experiment_id) do iter
                    captured_id[] = iter.id
                    error("boom")
                end

                iteration = DearDiary.get_iteration(captured_id[])
                @test !(isnothing(iteration.end_date))
                @test iteration.status_id == (Integer(DearDiary.FAILED))
                @test occursin("boom", iteration.error_message)
            end

            @testset "propagates parent_iteration_id" begin
                user = DearDiary.get_user_by_username("default")
                project_id, _ = DearDiary.create_project(user.id, "Withiter Sweep Project")
                experiment_id, _ = DearDiary.create_experiment(
                    project_id, DearDiary.IN_PROGRESS, "Sweep"
                )
                parent_id, _ = DearDiary.create_iteration(experiment_id)

                child_id = DearDiary.with_iteration(
                    experiment_id; parent_iteration_id=parent_id
                ) do iter
                    iter.id
                end

                child = DearDiary.get_iteration(child_id)
                @test child.parent_iteration_id == parent_id
                @test child.status_id == (Integer(DearDiary.SUCCEEDED))
            end

            @testset "raises when experiment cannot accept iterations" begin
                user = DearDiary.get_user_by_username("default")
                project_id, _ = DearDiary.create_project(
                    user.id, "Withiter Stopped Project"
                )
                experiment_id, _ = DearDiary.create_experiment(
                    project_id, DearDiary.IN_PROGRESS, "Stopped Experiment"
                )
                DearDiary.update_experiment(
                    experiment_id, DearDiary.STOPPED, nothing, nothing, nothing
                )

                @test_throws ArgumentError DearDiary.with_iteration(experiment_id) do _
                    error("should not run")
                end
            end
        end

        @testset verbose = true "get project id" begin
            user = DearDiary.get_user_by_username("default")
            project_id, _ = DearDiary.create_project(user.id, "Test Project")
            experiment_id, _ = DearDiary.create_experiment(
                project_id, DearDiary.IN_PROGRESS, "Test experiment"
            )
            iteration_id, _ = DearDiary.create_iteration(experiment_id)

            @testset "with existing parent experiment" begin
                iteration = DearDiary.get_iteration(iteration_id)
                @test (DearDiary.get_project_id(iteration)) == project_id
            end

            @testset "with deleted parent experiment" begin
                iteration = DearDiary.get_iteration(iteration_id)
                DearDiary.delete_experiment(experiment_id)
                @test isnothing((DearDiary.get_project_id(iteration)))
            end
        end

        @testset verbose = true "delete iteration is refused while a version is registered" begin
            user = DearDiary.get_user_by_username("default")
            project_id, _ = DearDiary.create_project(user.id, "Registered iteration")
            experiment_id, _ = DearDiary.create_experiment(
                project_id, DearDiary.IN_PROGRESS, "E"
            )
            iteration_id, _ = DearDiary.create_iteration(experiment_id)
            DearDiary.create_parameter(iteration_id, "depth", 3)
            model_id, _ = DearDiary.create_model(project_id, "forest")
            version_id, _ = DearDiary.create_modelversion(
                model_id, iteration_id, nothing, "v1"
            )

            @test !DearDiary.delete_iteration(iteration_id)
            # Nothing was removed half-way.
            @test length(DearDiary.get_parameters(iteration_id)) == 1
            @test length(DearDiary.get_modelversions(DearDiary.Iteration, iteration_id)) ==
                1

            @test DearDiary.delete_modelversion(version_id)
            @test isempty(DearDiary.get_modelversions(DearDiary.Iteration, iteration_id))
            @test DearDiary.delete_iteration(iteration_id)
            @test !DearDiary.delete_iteration(iteration_id)
        end
    end
end
