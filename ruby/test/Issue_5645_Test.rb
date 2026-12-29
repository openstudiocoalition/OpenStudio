########################################################################################################################
#  OpenStudio(R), Copyright (c) Alliance for Energy Innovation, LLC.
#  See also https://openstudio.net/license
########################################################################################################################

require 'openstudio'
require 'minitest/autorun'
require 'tempfile'

# Regression test for #5645: SWIG 4.2.0 broke methods taking or returning std::vector<T> where T is
# only forward-declared in the module that defines the method, and the real type (plus its
# %template(...Vector)) lives in a separate, dependent SWIG module.
class Issue_5645_Test < Minitest::Test
  def test_model_vector_returns
    model = OpenStudio::Model::Model.new
    building = model.getBuilding
    space = OpenStudio::Model::Space.new(model)
    vertices = OpenStudio::Point3dVector.new
    [[0, 0, 1], [0, 0, 0], [0, 1, 0], [0, 1, 1]].each do |coordinates|
      vertices.push(OpenStudio::Point3d.new(*coordinates))
    end
    surface = OpenStudio::Model::Surface.new(vertices, model)

    assert_instance_of(OpenStudio::Model::ThermalZoneVector, building.thermalZones)
    assert_instance_of(OpenStudio::Model::WaterUseEquipmentVector, space.waterUseEquipment)
    assert_instance_of(OpenStudio::Model::ZoneMixingVector, space.zoneMixing)
    assert_instance_of(OpenStudio::Model::ZoneMixingVector, space.supplyZoneMixing)
    assert_instance_of(OpenStudio::Model::ZoneMixingVector, space.exhaustZoneMixing)
    assert_instance_of(OpenStudio::Model::GeneratorPhotovoltaicVector, surface.generatorPhotovoltaics)
    assert_equal(0, building.thermalZones.size)
    assert_equal(0, space.waterUseEquipment.size)
    assert_equal(0, space.zoneMixing.size)
    assert_equal(0, space.supplyZoneMixing.size)
    assert_equal(0, space.exhaustZoneMixing.size)
    assert_equal(0, surface.generatorPhotovoltaics.size)

    zone = OpenStudio::Model::ThermalZone.new(model)
    equipment_definition = OpenStudio::Model::WaterUseEquipmentDefinition.new(model)
    equipment = OpenStudio::Model::WaterUseEquipment.new(equipment_definition)
    assert(equipment.setSpace(space))
    mixing = OpenStudio::Model::ZoneMixing.new(space)
    source_space = OpenStudio::Model::Space.new(model)
    assert(mixing.setSourceSpace(source_space))
    generator = OpenStudio::Model::GeneratorPhotovoltaic.simple(model)
    assert(generator.setSurface(surface))

    assert_equal(zone.handle, building.thermalZones[0].handle)
    assert_equal(equipment.handle, space.waterUseEquipment[0].handle)
    assert_equal(mixing.handle, space.zoneMixing[0].handle)
    assert_equal(mixing.handle, space.supplyZoneMixing[0].handle)
    assert_equal(0, space.exhaustZoneMixing.size)
    assert_equal(mixing.handle, source_space.exhaustZoneMixing[0].handle)
    assert_equal(generator.handle, surface.generatorPhotovoltaics[0].handle)
  end

  def test_resource_vector_returns
    model = OpenStudio::Model::Model.new
    lights_definition = OpenStudio::Model::LightsDefinition.new(model)
    exterior_definition = OpenStudio::Model::ExteriorLightsDefinition.new(model)
    performance = OpenStudio::Model::CoilCoolingDXCurveFitPerformance.new(
      model, OpenStudio::Model::CoilCoolingDXCurveFitOperatingMode.new(model)
    )
    hx_performance = OpenStudio::Model::HeatExchangerDesiccantBalancedFlowPerformanceDataType1.new(model)

    assert_instance_of(OpenStudio::Model::SpaceLoadInstanceVector, lights_definition.instances)
    assert_instance_of(OpenStudio::Model::ExteriorLoadInstanceVector, exterior_definition.instances)
    assert_instance_of(OpenStudio::Model::CoilCoolingDXVector, performance.coilCoolingDXs)
    assert_instance_of(OpenStudio::Model::HeatExchangerDesiccantBalancedFlowVector, hx_performance.heatExchangerDesiccantBalancedFlows)
    assert_equal(0, lights_definition.instances.size)
    assert_equal(0, exterior_definition.instances.size)
    assert_equal(0, performance.coilCoolingDXs.size)
    assert_equal(0, hx_performance.heatExchangerDesiccantBalancedFlows.size)

    lights = OpenStudio::Model::Lights.new(lights_definition)
    exterior = OpenStudio::Model::ExteriorLights.new(exterior_definition)
    coil = OpenStudio::Model::CoilCoolingDX.new(model, performance)
    hx = OpenStudio::Model::HeatExchangerDesiccantBalancedFlow.new(model, hx_performance)
    assert_equal(lights.handle, lights_definition.instances[0].handle)
    assert_equal(exterior.handle, exterior_definition.instances[0].handle)
    assert_equal(coil.handle, performance.coilCoolingDXs[0].handle)
    assert_equal(hx.handle, hx_performance.heatExchangerDesiccantBalancedFlows[0].handle)

    Tempfile.create('openstudio-external-file') do |file|
      external = OpenStudio::Model::ExternalFile.getExternalFile(model, file.path, false).get
      assert_instance_of(OpenStudio::Model::ChillerElectricASHRAE205Vector, external.chillerElectricASHRAE205s)
      assert_equal(0, external.chillerElectricASHRAE205s.size)
    end
  end

  def test_vrf_terminal_vectors
    model = OpenStudio::Model::Model.new
    [
      OpenStudio::Model::AirConditionerVariableRefrigerantFlowFluidTemperatureControl,
      OpenStudio::Model::AirConditionerVariableRefrigerantFlowFluidTemperatureControlHR
    ].each do |type|
      system = type.new(model)
      assert_instance_of(OpenStudio::Model::ZoneHVACTerminalUnitVariableRefrigerantFlowVector, system.terminals)
      assert_equal(0, system.terminals.size)
      terminal = OpenStudio::Model::ZoneHVACTerminalUnitVariableRefrigerantFlow.new(model, true)
      assert(system.addTerminal(terminal))
      assert_equal(terminal.handle, system.terminals[0].handle)
    end
  end

  def test_transition_zone_vector
    model = OpenStudio::Model::Model.new
    vertices = OpenStudio::Point3dVector.new
    [[0, 0, 1], [0, 0, 0], [0, 1, 0], [0, 1, 1]].each do |coordinates|
      vertices.push(OpenStudio::Point3d.new(*coordinates))
    end
    dome = OpenStudio::Model::SubSurface.new(vertices, model)
    diffuser = OpenStudio::Model::SubSurface.new(vertices, model)
    assert(dome.setSubSurfaceType('TubularDaylightDome'))
    assert(diffuser.setSubSurfaceType('TubularDaylightDiffuser'))
    tubular = OpenStudio::Model::DaylightingDeviceTubular.new(dome, diffuser, OpenStudio::Model::Construction.new(model))
    assert_instance_of(OpenStudio::Model::TransitionZoneVector, tubular.transitionZones)
    assert_equal(0, tubular.transitionZones.size)

    zone = OpenStudio::Model::ThermalZone.new(model)
    zones = OpenStudio::Model::TransitionZoneVector.new
    zones.push(OpenStudio::Model::TransitionZone.new(zone, 0.5))
    assert(tubular.addTransitionZones(zones))
    assert_equal(zone.handle, tubular.transitionZones[0].thermalZone.handle)
  end

  def test_gltf_model_vector_arguments
    model = OpenStudio::Model::Model.new
    groups = OpenStudio::Model::PlanarSurfaceGroupVector.new
    groups.push(OpenStudio::Model::Space.new(model))
    assert_instance_of(OpenStudio::Gltf::GltfBoundingBox, OpenStudio::Gltf::GltfBoundingBox.new(groups))

    story = OpenStudio::Model::BuildingStory.new(model)
    story.setName('Story')
    stories = OpenStudio::Model::BuildingStoryVector.new
    stories.push(story)
    metadata = OpenStudio::Gltf::GltfMetaData.new
    metadata.setBuildingStoryNames(stories)
    assert_equal('Story', metadata.buildingStoryNames[0])
  end

  def test_ShadowCalculation_addShadingZoneGroup
    model = OpenStudio::Model::Model.new
    zone = OpenStudio::Model::ThermalZone.new(model)
    sc = model.getShadowCalculation

    zone_vector = OpenStudio::Model::ThermalZoneVector.new
    zone_vector.push(zone)

    assert(sc.addShadingZoneGroup(zone_vector))
    zones = sc.getShadingZoneGroup(0)
    assert_equal(1, zones.size)
    assert_equal(zone.handle, zones[0].handle)
  end

  def test_ShadingControl_addSubSurfaces_setSubSurfaces
    model = OpenStudio::Model::Model.new
    blind = OpenStudio::Model::Blind.new(model)
    shadingControl = OpenStudio::Model::ShadingControl.new(blind)

    vertices1 = OpenStudio::Point3dVector.new
    vertices1.push(OpenStudio::Point3d.new(0, 0, 1))
    vertices1.push(OpenStudio::Point3d.new(0, 0, 0))
    vertices1.push(OpenStudio::Point3d.new(1, 0, 0))
    vertices1.push(OpenStudio::Point3d.new(1, 0, 1))
    subSurface1 = OpenStudio::Model::SubSurface.new(vertices1, model)

    vertices2 = OpenStudio::Point3dVector.new
    vertices2.push(OpenStudio::Point3d.new(0, 1, 1))
    vertices2.push(OpenStudio::Point3d.new(0, 1, 0))
    vertices2.push(OpenStudio::Point3d.new(1, 1, 0))
    vertices2.push(OpenStudio::Point3d.new(1, 1, 1))
    subSurface2 = OpenStudio::Model::SubSurface.new(vertices2, model)

    subSurfaces = OpenStudio::Model::SubSurfaceVector.new
    subSurfaces.push(subSurface1)
    subSurfaces.push(subSurface2)

    assert_equal(0, shadingControl.numberofSubSurfaces)
    assert(shadingControl.addSubSurfaces(subSurfaces))
    assert_equal(2, shadingControl.numberofSubSurfaces)

    shadingControl.removeAllSubSurfaces
    assert_equal(0, shadingControl.numberofSubSurfaces)

    assert(shadingControl.setSubSurfaces(subSurfaces))
    assert_equal(2, shadingControl.numberofSubSurfaces)
  end
end
