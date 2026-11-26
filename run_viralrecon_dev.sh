 #!/bin/bash
# if any errors, then exit
set -e

###########################
# Author: Pooja Gupta

USAGE="
Purpose: Bash script to run viralrecon bioinformatic pipeline with wastewater sequencing data.

Usage: run_viralrecon_dev.sh <wastewater sequencing run_name> | tee -a viralrecon.log

Last updated on Jul 08,2026
"
###########################

echo "$USAGE"
run_name=$1
resume_option=$2

script_dir='/Volumes/NGS/Bioinformatics/ww_analysis_scripts/Wastewater-genomic-analysis'
analysis_dir='/Volumes/NGS_2/wastewater_sequencing'
mkdir -p /Volumes/NGS_2/wastewater_sequencing/$run_name/analysis/viralrecon
mkdir -p /Volumes/NGS_2/wastewater_sequencing/$run_name/analysis/viralrecon/work

#Creating required folders for analysis
ww_fastq=$analysis_dir/$run_name/raw_data/fastq
out_dir=$analysis_dir/$run_name/analysis/viralrecon
work_dir=$analysis_dir/$run_name/analysis/viralrecon/work
results=$analysis_dir/$run_name/results

infile=${run_name}_samplesheet.csv

echo "$(date) : Run Wastewater sample data with viralrecon for run $run_name"
echo "$(date) : First create input samplesheet for viralrecon pipeline"

if [ ! -f "$out_dir/${run_name}_samplesheet.csv" ]
    then
        echo "$(date) : $infile does not exist. Creating samplesheet required to run viralrecon"
        python $script_dir/conf-files/fastq_dir_to_samplesheet.py $ww_fastq $out_dir/$infile
        echo "$(date) : $infile Samplesheet generated" 
    else echo "$(date) : $infile already exists, starting viralrecon"
fi

#check R1 extension in the python script, if different from default

echo "$(date) : Running viralrecon"
#export SINGULARITY_CACHEDIR=/home/pgupta/singularity
#export NXF_SINGULARITY_CACHEDIR=/home/pgupta/singularity
# export APPTAINER_CACHEDIR=/home/pgupta/apptainer
# export NXF_APPTAINER_CACHEDIR=/home/pgupta/apptainer

#Use UPHL_viralrecon.config to update Pangolin container, if needed

nextflow run nf-core/viralrecon -r dev --input $out_dir/$infile --primer_set_version 5.3.2 \
                                    --primer_bed /Volumes/NGS_2/wastewater_sequencing/covidseq_ref/SARS-CoV-2_artic_v5.3.2_primer.6col.bed --outdir $out_dir -profile singularity \
                                    --platform illumina --protocol amplicon --genome MN908947.3 --kraken2_db /Volumes/NGS/Bioinformatics/pooja/kraken2_human.tar.gz --kraken2_db_name human \
                                    --kraken2_variants_host_filter true --skip_assembly true --skip_freyja --skip_pangolin --skip_nextclade \
                                    -c /Volumes/NGS/Bioinformatics/ww_analysis_scripts/UPHL_viralrecon_dev_fixed.config --variant_caller ivar --trim_primers true -params-file $script_dir/conf-files/UPHL_viralrecon_params.yml -w $work_dir

echo "$(date) : Copying variant long table result file to $results folder"
cp $out_dir/variants/ivar/variants_long_table.csv $results/${run_name}_variants_long_table.csv

echo "$(date) : Copying multiqc result files to the results folder"
cp $out_dir/multiqc/multiqc_report.html $results/${run_name}_multiqc_report.html
cp $out_dir/multiqc/summary_variants_metrics_mqc.csv $results/${run_name}_summary_variants_metrics_mqc.csv

echo "$(date) : Cleaning up...removing the work directory"
rm -r $work_dir