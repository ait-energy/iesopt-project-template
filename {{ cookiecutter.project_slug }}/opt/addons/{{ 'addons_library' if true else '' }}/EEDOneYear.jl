module EED_one_year

using IESopt
using JuMP

# Addon which enforces EED constraints for efficienct district heating systems that need to be met by 2035:
# - 50% of the heat demand must be covered by renewable energy sources (RES), waste heat (WH) or both   
# - OR 80% of the heat demand must be covered by RES, WH and/or high efficiency cogenerated heat (HECGH) with at 
#   least 35% from RES

# Necessary
# - Loading the addon in the config and giving the target year
#       addons: {EEDOneYear: {year: 2035}}
# - All RES components producing heat need to be tagges with "renewable"
# - All WH components producing heat need to be tagges with "waste_heat"
# - All HECGH components producing heat need to be tagges with "hecgh"
# - The heat producing components tagged need to be profiles or units for the add on to work correctly.
# - The demand component should be called 'demand_heat' or the add on should be adjusted to have the correct name

# Comments
# - This add on might use binary variables, so it will make your model a MILP.
# - The binary variables are only necessary if you have two criteria where either one could apply. Not all years require binary variables.
# - If you only need to enforce criterion one (ren+wh), you may give the addon the parameter 'EEDOneYear: {enforce_crit1: true}' in the config. This constraint is linear.

# Tips
# - Check out example 18_addons.iesopt.yaml for the use of addons and variables for addons

function initialize!(model::JuMP.Model, config::Dict{String, Any})
    @info "[EEDOneYear] Initializing"
    return true
end

function construct_constraints!(model::JuMP.Model, config::Dict{String, Any})
    enforce_crit1 = get(config, "enforce_crit1", false)

    # Define parameters
    if config["year"] == 2028
        min_ren_wh_share_crit1 = 0.5
        min_hecgh_share = 0.8
        min_ren_wh_hecgh_share = 0.5
        min_ren_share = 0.05
    elseif config["year"] == 2035
        min_ren_wh_share_crit1 = 0.5
        min_ren_wh_hecgh_share = 0.8
        min_ren_wh_share_crit2 = 0.35
    elseif config["year"] == 2040
        min_ren_wh_share_crit1 = 0.75
        min_ren_wh_hecgh_share = 0.95
        min_ren_wh_share_crit2 = 0.35
    elseif config["year"] == 2045
        min_ren_wh_share_crit1 = 0.75
        enforce_crit1 = true
    elseif config["year"] == 2050
        min_ren_wh_share_crit1 = 1.0
        enforce_crit1 = true
    else
        @critical("Please specify target year (2028, 2035, 2040, 2045, or 2050)")
    end

    # create binary parameters if necessary
    if !enforce_crit1
        JuMP.@variable(model, eed_criterion1, Bin)
        JuMP.@variable(model, eed_criterion3, Bin)
    end
    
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

    # Add constraints: 
    if enforce_crit1 # for 2045, 2050, and if enforce is switched on
        JuMP.@constraint(model, ren_wh_out_total >= demand_total * min_ren_wh_share_crit1)
    elseif config["year"] == 2028
        JuMP.@constraint(model, ren_wh_out_total >= demand_total * min_ren_wh_share_crit1 * eed_criterion1)

        JuMP.@constraint(model, hecgh_out_total >= demand_total * min_hecgh_share * (1-eed_criterion1-criterion3))

        JuMP.@constraint(model, ren_wh_hecgh_out_total >= demand_total * min_ren_wh_hecgh_share * criterion3)
        JuMP.@constraint(model, renewable_out_total >= demand_total * min_ren_share * criterion3)
    else
        JuMP.@constraint(model, ren_wh_out_total >= demand_total * min_ren_wh_share_crit2) # share of crit2 is smaller than in crit1, ergo always valid

        JuMP.@constraint(model, ren_wh_out_total >= demand_total * min_ren_wh_share_crit1 * eed_criterion1)
        JuMP.@constraint(model, ren_wh_hecgh_out_total >= demand_total * min_ren_wh_hecgh_share * (1-eed_criterion1))
    end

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
