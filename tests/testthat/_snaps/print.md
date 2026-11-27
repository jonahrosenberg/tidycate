# unfitted learners print their models

    Code
      print(s_learner(interaction_wf()))
    Output
      == S-learner [not fitted] ======================================================
      Outcome model: linear_reg (lm), with the treatment as a predictor
                     spend ~ (recency + history + newbie) * emailed
    Code
      print(t_learner(per_arm_wf()))
    Output
      == T-learner [not fitted] ======================================================
      Outcome model: linear_reg (lm), one per group
                     spend ~ recency + history + newbie
    Code
      print(x_learner(per_arm_tree_wf(), effect_model = parsnip::linear_reg(),
      propensity = 0.5))
    Output
      == X-learner [not fitted] ======================================================
      Outcome model: decision_tree (rpart), one per group
                     spend ~ recency + history + newbie
      Effect model:  linear_reg (lm), one per group
                     same formula as the outcome model
      Propensity:    0.5 (known)
    Code
      print(r_learner(per_arm_wf(), effect_model = parsnip::linear_reg(), propensity = propensity_wf()))
    Output
      == R-learner [not fitted] ======================================================
      Outcome model: linear_reg (lm), cross-fitted
                     spend ~ recency + history + newbie
      Effect model:  linear_reg (lm), weighted by (treatment - propensity)^2
                     same formula as the outcome model
      Propensity:    logistic_reg (glm), cross-fitted
                     emailed ~ recency + history + newbie
    Code
      print(dr_learner(per_arm_wf(), effect_model = parsnip::linear_reg(),
      propensity = 0.5))
    Output
      == DR-learner [not fitted] =====================================================
      Outcome model: linear_reg (lm), one per group, cross-fitted
                     spend ~ recency + history + newbie
      Effect model:  linear_reg (lm)
                     same formula as the outcome model
      Propensity:    0.5 (known)

# fitted learners print their outcome, treatment, rows, and models

    Code
      print(s_fit)
    Output
      == S-learner [fitted] ==========================================================
      Outcome:   spend (numeric)
      Treatment: emailed (treated = 1, control = 0)
      Training:  400 rows (193 treated, 207 control)
      
      -- Models ----------------------------------------------------------------------
      Outcome model: linear_reg (lm), with emailed as a predictor
                     spend ~ (recency + history + newbie) * emailed
    Code
      print(t_fit)
    Output
      == T-learner [fitted] ==========================================================
      Outcome:   spend (numeric)
      Treatment: emailed (treated = 1, control = 0)
      Training:  400 rows (193 treated, 207 control)
      
      -- Models ----------------------------------------------------------------------
      Outcome model: linear_reg (lm), one per group
                     spend ~ recency + history + newbie
    Code
      print(x_fit)
    Output
      == X-learner [fitted] ==========================================================
      Outcome:   spend (numeric)
      Treatment: emailed (treated = 1, control = 0)
      Training:  400 rows (193 treated, 207 control)
      
      -- Models ----------------------------------------------------------------------
      Outcome model: decision_tree (rpart), one per group
                     spend ~ recency + history + newbie
      Effect model:  linear_reg (lm), one per group
                     same formula as the outcome model
      Propensity:    0.5 (known)
    Code
      print(r_fit)
    Output
      == R-learner [fitted] ==========================================================
      Outcome:   spend (numeric)
      Treatment: emailed (treated = 1, control = 0)
      Training:  400 rows (193 treated, 207 control)
      
      -- Models ----------------------------------------------------------------------
      Outcome model: linear_reg (lm), cross-fitted
                     spend ~ recency + history + newbie
      Effect model:  linear_reg (lm), weighted by (treatment - propensity)^2
                     same formula as the outcome model
      Propensity:    logistic_reg (glm), cross-fitted
                     emailed ~ recency + history + newbie
                     estimates 0.32 to 0.64
      Folds:         5 from vfold_cv()
    Code
      print(dr_fit)
    Output
      == DR-learner [fitted] =========================================================
      Outcome:   spend (numeric)
      Treatment: emailed (treated = 1, control = 0)
      Training:  400 rows (193 treated, 207 control)
      
      -- Models ----------------------------------------------------------------------
      Outcome model: linear_reg (lm), one per group, cross-fitted
                     spend ~ recency + history + newbie
      Effect model:  linear_reg (lm)
                     same formula as the outcome model
      Propensity:    0.5 (known)
      Folds:         5 from vfold_cv(), stratified by emailed

# print() describes binary outcomes and other treatment codings

    Code
      print(binary_fit)
    Output
      == S-learner [fitted] ==========================================================
      Outcome:   big_spender (binary; effects are differences in the probability of "no")
      Treatment: emailed (treated = 1, control = 0)
      Training:  400 rows (193 treated, 207 control)
      
      -- Models ----------------------------------------------------------------------
      Outcome model: logistic_reg (glm), with emailed as a predictor
                     big_spender ~ (recency + history + newbie) * emailed
    Code
      print(character_fit)
    Output
      == X-learner [fitted] ==========================================================
      Outcome:   spend (numeric)
      Treatment: email_group (treated = "email", control = "none")
      Training:  400 rows (193 treated, 207 control)
      
      -- Models ----------------------------------------------------------------------
      Outcome model: linear_reg (lm), one per group
                     spend ~ recency + history + newbie
      Effect model:  linear_reg (lm), one per group
                     same formula as the outcome model
      Propensity:    logistic_reg (glm), fit on all rows
                     email_group ~ recency + history + newbie
    Code
      print(logical_fit)
    Output
      == T-learner [fitted] ==========================================================
      Outcome:   spend (numeric)
      Treatment: got_email (treated = TRUE, control = FALSE)
      Training:  400 rows (193 treated, 207 control)
      
      -- Models ----------------------------------------------------------------------
      Outcome model: linear_reg (lm), one per group
                     spend ~ recency + history + newbie

# print() shows recipes and add_variables() preprocessing

    Code
      print(t_learner(workflows::workflow(base_recipe, parsnip::linear_reg())))
    Output
      == T-learner [not fitted] ======================================================
      Outcome model: linear_reg (lm), one per group
                     recipe with no steps
    Code
      print(t_learner(workflows::workflow(one_step, parsnip::linear_reg())))
    Output
      == T-learner [not fitted] ======================================================
      Outcome model: linear_reg (lm), one per group
                     recipe: step_normalize()
    Code
      print(t_learner(workflows::workflow(seven_steps, parsnip::linear_reg())))
    Output
      == T-learner [not fitted] ======================================================
      Outcome model: linear_reg (lm), one per group
                     recipe: step_mutate(), step_mutate(), step_mutate(), step_mutate(), step_mutate(), and 2 more
    Code
      print(x_learner(variables_wf, effect_model = parsnip::linear_reg(), propensity = 0.5))
    Output
      == X-learner [not fitted] ======================================================
      Outcome model: linear_reg (lm), one per group
                     outcomes spend; predictors c(recency, history, newbie)
      Effect model:  linear_reg (lm), one per group
                     same variables as the outcome model
      Propensity:    0.5 (known)

# print() describes the R-learner's weights and user-made folds

    Code
      print(r_learner(per_arm_wf(), effect_model = lm_spec, propensity = 0.5))
    Output
      == R-learner [not fitted] ======================================================
      Outcome model: linear_reg (lm), cross-fitted
                     spend ~ recency + history + newbie
      Effect model:  linear_reg (lm)
                     same formula as the outcome model
      Propensity:    0.5 (known)
    Code
      print(weighted_fit)
    Output
      == R-learner [fitted] ==========================================================
      Outcome:   spend (numeric)
      Treatment: emailed (treated = 1, control = 0)
      Training:  400 rows (193 treated, 207 control)
      
      -- Models ----------------------------------------------------------------------
      Outcome model: linear_reg (lm), cross-fitted
                     spend ~ recency + history + newbie
      Effect model:  linear_reg (lm), weighted by (treatment - propensity)^2
                     same formula as the outcome model
      Propensity:    0.3 (known)
      Folds:         5 from vfold_cv()
    Code
      print(grouped_fit)
    Output
      == DR-learner [fitted] =========================================================
      Outcome:   spend (numeric)
      Treatment: emailed (treated = 1, control = 0)
      Training:  400 rows (193 treated, 207 control)
      
      -- Models ----------------------------------------------------------------------
      Outcome model: linear_reg (lm), one per group, cross-fitted
                     spend ~ recency + history + newbie
      Effect model:  linear_reg (lm)
                     same formula as the outcome model
      Propensity:    0.5 (known)
      Folds:         4 from group_vfold_cv(), grouped by recency

# print() counts propensities below 0.01 or above 0.99

    Code
      print(fitted)
    Output
      == DR-learner [fitted] =========================================================
      Outcome:   spend (numeric)
      Treatment: emailed (treated = 1, control = 0)
      Training:  400 rows (193 treated, 207 control)
      
      -- Models ----------------------------------------------------------------------
      Outcome model: linear_reg (lm), one per group, cross-fitted
                     spend ~ recency + history + newbie
      Effect model:  linear_reg (lm)
                     same formula as the outcome model
      Propensity:    logistic_reg (glm), cross-fitted
                     emailed ~ leak
                     estimates <0.001 to >0.999; 400 below 0.01 or above 0.99
      Folds:         5 from vfold_cv()

