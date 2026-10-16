module EED_one_year_2028

using IESopt
using JuMP


# Addon which enforces EED constraints for efficienct district heating systems that need to be met by 2028:
# - 50% of the heat demand must be covered by renewable energy sources (RES), waste heat (WH) or both   
# - OR 80% of the heat demand must be covered by high efficiency cogeneration (HECGH)
# - OR 50% of the heat demand must be covered by RES, WH and/or HECGH with at least 5% from RES

# Necessary
# - Loading the addon in the config 
#       addons: {EEDOneYear2028: {}}
# - All RES components producing heat need to be tagges with "renewable"
# - All WH components producing heat need to be tagges with "waste_heat"
# - All HECGH components producing heat need to be tagges with "hecgh"
# - The heat producing components tagged need to be profiles or units for the add on to work correctly.
# - The demand component should be called 'demand_heat' or the add on should be adjusted to have the correct name
# - The problem_type in your config file should be set to 'MILP'


# Comments
# - This add on uses binary variables, so it will make your model a MILP.
# - If you have a system where you are certain to have at least 5% of heat from renewable sources, the add on can 
#   be simplified to just the last condition (50% RES, WH or HECGH with at least 5% renewable) because if it meets the 
#   first condition (50% RES and/or WH) it will meet this one, and if we can be certain that 5% comes from RES, then if
#   it meets the second constraint (80% HECGH), it will met this one

# Tips
# - Check out example 18_addons.iesopt.yaml for the use of addons and variables for addons

#get the complete config 
function initialize!(model::JuMP.Model, config::Dict{String, Any})
    @info "[EEDOneYear2028] Initializing"
    return true
end

#construct the constraints
function construct_constraints!(model::JuMP.Model, config::Dict{String, Any})
    JuMP.@variable(model, x, Bin)
    JuMP.@variable(model, y, Bin)
    JuMP.@variable(model, z, Bin)

    # Define parameters
    min_ren_wh_share = 0.5
    min_hecgh_share = 0.8
    min_ren_wh_hecgh_share = 0.5
    min_ren_in_ren_wh_hecgh = 0.05
    
    # Get components by category
    renewable_components = get_components(model, tagged="renewable")
    waste_heat_components = get_components(model, tagged="waste_heat")
    hecgh_components = get_components(model, tagged="hecgh")

    # Calculate total outputs for each category
    renewable_out_total = 0.0
    for component in renewable_components
        renewable_out_total += get_heat_out(component)
    end
    
    hecgh_out_total = 0.0
    for component in hecgh_components
        hecgh_out_total += get_heat_out(component)
    end

    waste_heat_out_total = 0.0
    for component in waste_heat_components
        waste_heat_out_total += get_heat_out(component)
    end
    
    ren_wh_out_total = renewable_out_total + waste_heat_out_total
    ren_wh_hecgh_out_total = renewable_out_total + waste_heat_out_total + hecgh_out_total
    
    demand = get_component(model, "demand_heat")
    demand_total = sum(demand.exp.value)

    # # Add constraints: 
    # big M should be greater than demand
    M = 1000000 
        
    JuMP.@constraint(model, x+y+z >= 1)  
    JuMP.@constraint(model, ren_wh_out_total >= demand_total * min_ren_wh_share - M * (1-x))
    JuMP.@constraint(model, hecgh_out_total >= demand_total * min_hecgh_share - M * (1-y))
    JuMP.@constraint(model, ren_wh_hecgh_out_total >= demand_total * min_ren_wh_hecgh_share - M * (1-z))
    JuMP.@constraint(model, renewable_out_total >= demand_total * min_ren_in_ren_wh_hecgh - M * (1-z))

    return true
     
end   

# Functions for getting heat output from sources tagged (can be either a profile or a unit)
function get_heat_out(component::Profile)
    return sum(component.exp.value)
end

function get_heat_out(component::Unit)
    return sum(component.exp.out_heat)
end

end


